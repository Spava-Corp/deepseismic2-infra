$ErrorActionPreference = 'Stop'

$accountJson = az account show --output json
if ($LASTEXITCODE -ne 0) {
    throw 'Unable to read the authenticated Azure account.'
}
$account = $accountJson | ConvertFrom-Json

if ($account.tenantId -ne 'd12fb61e-6f2f-4809-9e8d-f9581ceb4fee' -or
    $account.id -ne '0e53bb5d-b0db-44cf-960f-e58d0f7fe5f7') {
    throw "Refusing Azure operations outside TinyCorp TC-OnlineLZ-00. Actual tenant: $($account.tenantId); subscription: $($account.id)."
}

Write-Host "Verified TinyCorp tenant $($account.tenantId), subscription $($account.id)."
