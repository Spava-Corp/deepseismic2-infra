# Databricks notebook source
# MAGIC %md
# MAGIC # Volve SEG-Y cloud-to-cloud copy (fast / threaded / resumable)
# MAGIC
# MAGIC Replaces the serial driver copy. Copies the whole `Seismic` subtree from the UC Delta Sharing
# MAGIC volume into the `raw` container via `wasbs://`, using a driver-side thread pool. Resumable:
# MAGIC skips files already present at the destination with a matching byte size.
# MAGIC
# MAGIC Prereqs: Marketplace share installed; secret scope `deepseismic2`/`storage-account-key`;
# MAGIC storage network gate open for the workspace NAT IP; destination HNS disabled (wasbs, not abfss).

# COMMAND ----------

import concurrent.futures as cf
import time

dbutils.widgets.text("source_volume_path", "/Volumes/equinor_asa_volve_data_village/public/volve", "Source UC volume path")
dbutils.widgets.text("target_wasbs_url", "wasbs://raw@stdeepseismic2devmx5otn.blob.core.windows.net/volve", "Target WASBS URL")
dbutils.widgets.text("subset_rel", "Seismic", "Relative subtree to copy")
dbutils.widgets.text("storage_account", "stdeepseismic2devmx5otn", "Storage account")
dbutils.widgets.text("secret_scope", "deepseismic2", "Secret scope")
dbutils.widgets.text("secret_key", "storage-account-key", "Secret key")
dbutils.widgets.dropdown("auth_mode", "sas", ["sas", "key"], "Auth mode")
dbutils.widgets.text("max_workers", "32", "Thread pool size")
dbutils.widgets.dropdown("dry_run", "false", ["true", "false"], "Dry run")

source_volume_path = dbutils.widgets.get("source_volume_path").rstrip("/")
target_wasbs_url = dbutils.widgets.get("target_wasbs_url").rstrip("/")
subset_rel = dbutils.widgets.get("subset_rel").strip("/")
storage_account = dbutils.widgets.get("storage_account")
secret_scope = dbutils.widgets.get("secret_scope")
secret_key = dbutils.widgets.get("secret_key")
auth_mode = dbutils.widgets.get("auth_mode").lower()
max_workers = int(dbutils.widgets.get("max_workers"))
dry_run = dbutils.widgets.get("dry_run").lower() == "true"

# Parse container from wasbs://<container>@<acct>.blob.core.windows.net/<path>
rest = target_wasbs_url.split("://", 1)[1]
container = rest.split("@", 1)[0]
path_after = rest.split("/", 1)[1] if "/" in rest else ""

if auth_mode == "sas":
    # ABFS driver + AAD user-delegation SAS (FixedSASTokenProvider). Works with shared-key
    # auth disabled by policy. Uses the dfs endpoint (valid for non-HNS blob accounts too).
    sas = dbutils.secrets.get(scope=secret_scope, key=secret_key)
    ep = f"{storage_account}.dfs.core.windows.net"
    spark.conf.set("fs.azure.account.hns.enabled", "false")
    spark.conf.set(f"fs.azure.account.auth.type.{ep}", "SAS")
    spark.conf.set(
        f"fs.azure.sas.token.provider.type.{ep}",
        "org.apache.hadoop.fs.azurebfs.sas.FixedSASTokenProvider",
    )
    spark.conf.set(f"fs.azure.sas.fixed.token.{ep}", sas)
    target_root_url = f"abfss://{container}@{ep}/{path_after}".rstrip("/")
else:
    spark.conf.set(
        f"fs.azure.account.key.{storage_account}.blob.core.windows.net",
        dbutils.secrets.get(scope=secret_scope, key=secret_key),
    )
    target_root_url = target_wasbs_url

src_root = f"{source_volume_path}/{subset_rel}"
dst_root = f"{target_root_url}/{subset_rel}"
print(f"SRC: {src_root}")
print(f"DST: {dst_root}")
print(f"max_workers={max_workers} dry_run={dry_run}")

# COMMAND ----------

GB = 1024 ** 3


def walk(root):
    """Yield (path, size) for every file under root (recursive)."""
    stack = [root.rstrip("/")]
    while stack:
        cur = stack.pop()
        try:
            entries = dbutils.fs.ls(cur)
        except Exception as exc:
            print(f"WARN list {cur}: {exc}")
            continue
        for e in entries:
            if e.isDir():
                stack.append(e.path.rstrip("/"))
            else:
                yield e.path, int(e.size)


print("Listing source ...")
t0 = time.time()
src_files = list(walk(src_root))
src_bytes = sum(s for _, s in src_files)
print(f"Source: {len(src_files):,} files, {src_bytes/GB:,.2f} GiB ({time.time()-t0:,.0f}s)")

print("Listing existing destination (for resume) ...")
t0 = time.time()
dst_existing = {}
for p, s in walk(dst_root):
    rel = p[len(dst_root):].lstrip("/")
    dst_existing[rel] = s
print(f"Destination already has {len(dst_existing):,} files ({time.time()-t0:,.0f}s)")

# COMMAND ----------

# Build work list, skipping files already copied with matching size.
work = []
skipped = 0
for src_path, size in src_files:
    rel = src_path[len(src_root):].lstrip("/")
    if dst_existing.get(rel) == size:
        skipped += 1
        continue
    work.append((src_path, f"{dst_root}/{rel}", size, rel))

work_bytes = sum(w[2] for w in work)
print(f"To copy: {len(work):,} files, {work_bytes/GB:,.2f} GiB | already present (skipped): {skipped:,}")

if dry_run:
    for s, d, sz, rel in work[:25]:
        print(f"  WOULD COPY {rel} ({sz/GB:.3f} GiB)")
    print("DRY RUN complete; no files copied.")
    dbutils.notebook.exit("dry-run")

if not work:
    print("Nothing to copy — destination already complete.")
    dbutils.notebook.exit("already-complete")

# COMMAND ----------

done = {"n": 0, "bytes": 0}
failures = []
lock_start = time.time()


def copy_one(item):
    src_path, dst_path, size, rel = item
    try:
        dbutils.fs.cp(src_path, dst_path, recurse=False)
        return (rel, size, None)
    except Exception as exc:
        return (rel, size, str(exc))


print(f"Starting copy of {len(work):,} files with {max_workers} workers ...")
with cf.ThreadPoolExecutor(max_workers=max_workers) as ex:
    for i, (rel, size, err) in enumerate(ex.map(copy_one, work), start=1):
        if err:
            failures.append((rel, err))
            print(f"ERROR {rel}: {err}")
        else:
            done["n"] += 1
            done["bytes"] += size
        if i % 20 == 0 or i == len(work):
            elapsed = time.time() - lock_start
            mbps = (done["bytes"] / (1024 ** 2)) / max(elapsed, 1)
            print(f"[{i:,}/{len(work):,}] copied={done['n']:,} "
                  f"{done['bytes']/GB:,.1f} GiB, {mbps:,.0f} MiB/s, {elapsed:,.0f}s, fails={len(failures)}")

print(f"DONE: copied {done['n']:,} files, {done['bytes']/GB:,.2f} GiB, failures={len(failures)}")
if failures:
    for rel, err in failures[:20]:
        print(f"  FAIL {rel}: {err}")
    raise RuntimeError(f"{len(failures)} files failed to copy; first: {failures[0]}")
print("Copy complete.")
