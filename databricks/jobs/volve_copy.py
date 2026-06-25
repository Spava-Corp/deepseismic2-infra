# Databricks notebook source
# MAGIC %md
# MAGIC # Volve SEG-Y cloud-to-cloud copy
# MAGIC
# MAGIC Prerequisites:
# MAGIC - User `x3nc0n` has installed the Databricks Marketplace listing **Equinor Volve Data Village** into Unity Catalog.
# MAGIC - Catalog/schema/volume path exists, e.g. `/Volumes/equinor_asa_volve_data_village/public/volve`.
# MAGIC - Secret scope `deepseismic2` contains key `storage-account-key` for `stdeepseismic2devmx5otn`.
# MAGIC - Storage network gate is open for the Databricks managed-VNet NAT IP, or a private route exists.
# MAGIC - Destination storage has HNS disabled, so this job intentionally uses `wasbs://`, not `abfss://`.

# COMMAND ----------

from fnmatch import fnmatch
from concurrent.futures import ThreadPoolExecutor, as_completed
import base64
import hashlib
import hmac
from datetime import datetime, timezone
from urllib.parse import urlparse
from typing import Iterable

result_lines = []


def record(message: str) -> None:
    print(message)
    result_lines.append(message)

# PARAMS. Override these with Databricks widgets/job parameters on execution day.
dbutils.widgets.text("source_volume_path", "/Volumes/equinor_asa_volve_data_village/public/volve", "Source UC volume path")
dbutils.widgets.text("target_wasbs_url", "wasbs://raw@stdeepseismic2devmx5otn.blob.core.windows.net/volve", "Target WASBS URL")
dbutils.widgets.text("subset_glob", "Seismic/**/*.segy", "Relative glob to copy; use **/* for everything")
dbutils.widgets.dropdown("dry_run", "true", ["true", "false"], "Dry run")
dbutils.widgets.dropdown("force_copy", "false", ["true", "false"], "Copy even when dry_run is true")
dbutils.widgets.text("storage_account", "stdeepseismic2devmx5otn", "Storage account")
dbutils.widgets.text("secret_scope", "deepseismic2", "Secret scope")
dbutils.widgets.text("secret_key", "storage-account-key", "Secret key")
dbutils.widgets.text("storage_account_key_value", "", "Optional storage key value or Databricks secret reference")
dbutils.widgets.text("copy_workers", "8", "Fallback Azure SDK copy workers")

source_volume_path = dbutils.widgets.get("source_volume_path").rstrip("/")
target_wasbs_url = dbutils.widgets.get("target_wasbs_url").rstrip("/")
subset_glob = dbutils.widgets.get("subset_glob").strip() or "**/*"
dry_run_param = dbutils.widgets.get("dry_run").lower() == "true"
force_copy = dbutils.widgets.get("force_copy").lower() == "true"
dry_run = dry_run_param and not force_copy
storage_account = dbutils.widgets.get("storage_account")
secret_scope = dbutils.widgets.get("secret_scope")
secret_key = dbutils.widgets.get("secret_key")
storage_account_key_value = dbutils.widgets.get("storage_account_key_value")
copy_workers = int(dbutils.widgets.get("copy_workers") or "8")

if dry_run:
    record("DRY RUN: skipping target storage credential configuration.")
else:
    storage_account_key = storage_account_key_value or dbutils.secrets.get(scope=secret_scope, key=secret_key)
    storage_conf_key = f"fs.azure.account.key.{storage_account}.blob.core.windows.net"
    try:
        spark.conf.set(storage_conf_key, storage_account_key)
    except Exception as exc:
        record(f"WARN: spark.conf.set was unavailable: {exc}")
        try:
            spark.sparkContext._jsc.hadoopConfiguration().set(storage_conf_key, storage_account_key)
        except Exception as hadoop_exc:
            record(f"WARN: Hadoop configuration was unavailable; Azure SDK fallback will be used if needed: {hadoop_exc}")

record("Volve copy parameters")
record(f"  source_volume_path: {source_volume_path}")
record(f"  target_wasbs_url:    {target_wasbs_url}")
record(f"  subset_glob:         {subset_glob}")
record(f"  dry_run:             {dry_run}")
record(f"  force_copy:          {force_copy}")
record(f"  storage_account:     {storage_account}")
record(f"  secret_scope/key:    {secret_scope}/{secret_key}")
record(f"  copy_workers:        {copy_workers}")

# COMMAND ----------

GB = 1024 ** 3
TB = 1024 ** 4


def walk_files(root: str) -> Iterable[object]:
    stack = [root.rstrip("/")]
    while stack:
        current = stack.pop()
        try:
            entries = dbutils.fs.ls(current)
        except Exception as exc:
            record(f"WARN: unable to list {current}: {exc}")
            continue
        for entry in entries:
            if entry.isDir():
                stack.append(entry.path.rstrip("/"))
            else:
                yield entry


def summarize_tree(path: str, files: list[object] | None = None) -> tuple[int, int]:
    count = 0
    size = 0
    for file_info in files if files is not None else walk_files(path):
        count += 1
        size += int(file_info.size)
    record(f"SIZE {path}: {count:,} files, {size:,} bytes ({size / GB:,.2f} GiB, {size / TB:,.2f} TiB)")
    return count, size

def bulk_copy_root(pattern: str) -> str | None:
    if pattern.endswith("/**/*"):
        root = pattern[:-len("/**/*")]
    elif pattern.endswith("/**"):
        root = pattern[:-len("/**")]
    else:
        return None
    if root and not any(char in root for char in "*?["):
        return root.strip("/")
    return None


recursive_root = bulk_copy_root(subset_glob)
walk_root = f"{source_volume_path}/{recursive_root}" if recursive_root else source_volume_path
matched_files = []
walked_files = []
for file_info in walk_files(walk_root):
    walked_files.append(file_info)
    normalized_path = file_info.path.removeprefix("dbfs:")
    relative_path = normalized_path[len(source_volume_path):].lstrip("/")
    if fnmatch(relative_path, subset_glob):
        matched_files.append((normalized_path, relative_path, int(file_info.size)))

record("Sizing pre-step; capture this output for cost/scope actuals.")
if recursive_root:
    summarize_tree(walk_root, walked_files)
else:
    summarize_tree(source_volume_path, walked_files)
    summarize_tree(f"{source_volume_path}/Seismic")
    summarize_tree(source_volume_path.rstrip("/").removesuffix("/volve") + "/volvezipfiles")

# COMMAND ----------

matched_size = sum(size for _, _, size in matched_files)
record(f"Matched copy set: {len(matched_files):,} files, {matched_size:,} bytes ({matched_size / GB:,.2f} GiB, {matched_size / TB:,.2f} TiB)")
for source_path, relative_path, size in matched_files[:25]:
    record(f"  {relative_path} ({size:,} bytes)")
if len(matched_files) > 25:
    record(f"  ... {len(matched_files) - 25:,} more files")

st10010_matches = [
    (relative_path, size)
    for _, relative_path, size in matched_files
    if "ST10010" in relative_path.upper()
]
if st10010_matches:
    record("ST10010 candidate files:")
    for relative_path, size in st10010_matches[:25]:
        record(f"  {relative_path} ({size:,} bytes)")
    if len(st10010_matches) > 25:
        record(f"  ... {len(st10010_matches) - 25:,} more ST10010 files")


if dry_run:
    record("DRY RUN: no files copied. Re-run with dry_run=false after Marketplace share and network gate are ready.")
else:
    if not matched_files:
        raise RuntimeError("No files matched the requested subset_glob; refusing to run an empty copy.")

    def rest_copy_files(files: list[tuple[str, str, int]]) -> None:
        import requests
        parsed = urlparse(target_wasbs_url.replace("wasbs://", "https://", 1))
        container = parsed.username
        account_host = parsed.hostname
        account_name = account_host.split(".", 1)[0]
        target_prefix = parsed.path.strip("/")
        account_key = base64.b64decode(storage_account_key)

        def auth_headers(
            verb: str,
            container_name: str,
            blob_name: str,
            query: dict[str, str],
            content_length: int,
            content_type: str = "",
        ) -> dict[str, str]:
            now = datetime.now(timezone.utc).strftime("%a, %d %b %Y %H:%M:%S GMT")
            headers = {
                "x-ms-date": now,
                "x-ms-version": "2023-11-03",
            }
            canonical_headers = "".join(f"{name}:{value}\n" for name, value in sorted(headers.items()))
            canonical_resource = f"/{account_name}/{container_name}/{blob_name}"
            for name, value in sorted((query or {}).items()):
                canonical_resource += f"\n{name}:{value}"
            string_to_sign = (
                f"{verb}\n\n\n{content_length}\n\n{content_type}\n\n\n\n\n\n\n"
                f"{canonical_headers}{canonical_resource}"
            )
            signature = base64.b64encode(
                hmac.new(account_key, string_to_sign.encode("utf-8"), hashlib.sha256).digest()
            ).decode("ascii")
            headers["Authorization"] = f"SharedKey {account_name}:{signature}"
            return headers

        def copy_one(item: tuple[str, str, int]) -> tuple[str, int]:
            source_path, relative_path, size = item
            blob_name = f"{target_prefix}/{relative_path}" if target_prefix else relative_path
            blob_name = blob_name.replace("\\", "/")
            blob_url = f"https://{account_host}/{container}/{blob_name}"
            block_ids = []
            block_size = 100 * 1024 * 1024
            with open(source_path, "rb") as data:
                index = 0
                while True:
                    chunk = data.read(block_size)
                    if not chunk:
                        break
                    block_id = base64.b64encode(f"{index:08d}".encode("ascii")).decode("ascii")
                    query = {"comp": "block", "blockid": block_id}
                    response = requests.put(
                        blob_url,
                        params=query,
                        data=chunk,
                        headers=auth_headers("PUT", container, blob_name, query, len(chunk)),
                        timeout=600,
                    )
                    response.raise_for_status()
                    block_ids.append(block_id)
                    index += 1
            block_list = "<?xml version=\"1.0\" encoding=\"utf-8\"?><BlockList>" + "".join(
                f"<Latest>{block_id}</Latest>" for block_id in block_ids
            ) + "</BlockList>"
            query = {"comp": "blocklist"}
            headers = auth_headers("PUT", container, blob_name, query, len(block_list), "application/xml")
            headers["Content-Type"] = "application/xml"
            response = requests.put(
                blob_url,
                params=query,
                data=block_list,
                headers=headers,
                timeout=600,
            )
            response.raise_for_status()
            return relative_path, size

        copied_count = 0
        copied_bytes = 0
        with ThreadPoolExecutor(max_workers=copy_workers) as executor:
            futures = [executor.submit(copy_one, item) for item in files]
            for future in as_completed(futures):
                relative_path, size = future.result()
                copied_count += 1
                copied_bytes += size
                if copied_count <= 25 or copied_count % 25 == 0 or copied_count == len(files):
                    record(f"REST COPIED {copied_count:,}/{len(files):,}: {relative_path} ({size:,} bytes)")
        record(f"REST copy complete: {copied_count:,} files, {copied_bytes:,} bytes")

    if recursive_root:
        source_path = f"{source_volume_path}/{recursive_root}"
        destination_path = f"{target_wasbs_url}/{recursive_root}"
        record(f"REST BULK COPY {source_path} -> {destination_path} ({len(matched_files):,} files)")
        rest_copy_files(matched_files)
    else:
        failures = []
        for index, (source_path, relative_path, size) in enumerate(matched_files, start=1):
            destination_path = f"{target_wasbs_url}/{relative_path}"
            record(f"[{index:,}/{len(matched_files):,}] COPY {source_path} -> {destination_path} ({size:,} bytes)")
            try:
                dbutils.fs.cp(source_path, destination_path, recurse=False)
            except Exception as exc:
                failures.append((source_path, destination_path, str(exc)))
                record(f"ERROR: {source_path} -> {destination_path}: {exc}")
        if failures:
            raise RuntimeError(f"Copy failed for {len(failures)} files; first failure: {failures[0]}")
    record("Copy complete.")

dbutils.notebook.exit("\n".join(result_lines))
