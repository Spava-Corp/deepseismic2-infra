param(
    [Parameter(Mandatory)]
    [ValidateScript({ $_.Scheme -eq 'https' -and -not $_.UserInfo -and $_.AbsolutePath -eq '/' -and -not $_.Query -and -not $_.Fragment })]
    [uri]$BaseUrl,
    [string]$SurveyId = '',
    [ValidateRange(30, 1800)]
    [int]$InferenceTimeoutSeconds = 600
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = $BaseUrl.AbsoluteUri.TrimEnd('/')
$sessionHash = [guid]::NewGuid().ToString('N')

function Invoke-Gradio {
    param([string]$Name, [object[]]$Data)

    $body = @{ data = $Data; session_hash = $sessionHash } | ConvertTo-Json -Depth 20 -Compress
    $event = Invoke-RestMethod -Uri "$base/gradio_api/call/$Name" -Method Post `
        -ContentType 'application/json' -Body $body -TimeoutSec 120
    if (-not $event.event_id) { throw "$Name did not return an event ID." }
    $response = Invoke-WebRequest -Uri "$base/gradio_api/call/$Name/$($event.event_id)" -TimeoutSec 180
    $eventType = ''
    $completed = $false
    $result = $null
    foreach ($line in ($response.Content -split '\r?\n')) {
        if ($line.StartsWith('event: ')) {
            $eventType = $line.Substring(7).Trim()
        } elseif ($line.StartsWith('data: ')) {
            if ($eventType -eq 'error') { throw "$Name returned an error event: $($line.Substring(6))" }
            if ($eventType -eq 'complete') {
                $result = ConvertFrom-Json -InputObject $line.Substring(6) -AsHashtable -NoEnumerate
                $completed = $true
            }
        }
    }
    if (-not $completed -or $null -eq $result) { throw "$Name did not complete." }
    $serialized = ConvertTo-Json -InputObject $result -Depth 20 -Compress
    if ($serialized -match 'Browse error|Agent error|AuthenticationError|PermissionDenied|AuthorizationPermissionMismatch' `
        -or $serialized.Contains([char]::ConvertFromUtf32(0x1F534))) {
        throw "$Name failed: $serialized"
    }
    return ,$result
}

foreach ($container in @('raw', 'staged', 'features', 'results', 'catalog')) {
    $null = Invoke-Gradio -Name '_on_container_change' -Data @($container)
    Write-Host "Storage browse passed: $container"
}

$chat = Invoke-Gradio -Name '_send' -Data @('Reply with OK only. Do not call tools.', @(), 'Auto')
$assistantText = ($chat[0] | Where-Object { $_.role -eq 'assistant' } |
    ForEach-Object { $_.content } | ForEach-Object { $_.text }) -join ''
if ($assistantText.Trim() -ne 'OK') { throw "Chat did not return the expected model response: $assistantText" }
Write-Host 'OpenAI chat passed.'

if (-not $SurveyId) {
    Write-Warning 'Inference was not checked: configure SERVING_SMOKE_SURVEY after migrating a survey and checkpoint.'
    return
}

$null = Invoke-Gradio -Name '_refresh_surveys' -Data @()
$survey = Invoke-Gradio -Name '_on_survey_change' -Data @($SurveyId, $false, $false)
if ($survey[2] -notmatch '\*\*Live\*\*' -or -not $survey[1]) {
    throw "Survey viewer did not load real data: $($survey[2])"
}
$inline = [int]$survey[0].value
$queued = Invoke-Gradio -Name '_start_inference' -Data @($inline)
if ($queued[1] -notmatch '\*\*Queued\*\*') { throw "Inference was not queued: $($queued[1])" }
Write-Host $queued[1]

$deadline = [DateTimeOffset]::UtcNow.AddSeconds($InferenceTimeoutSeconds)
do {
    Start-Sleep -Seconds 5
    $status = Invoke-Gradio -Name '_check_inference' -Data @($inline, $true, $false)
    if ($status[1] -match '\*\*Complete\*\*') {
        if (-not $status[0] -or $status[1] -notmatch 'fault overlay from run' -or $status[1] -match 'overlay unavailable') {
            throw "Inference completed without a readable result overlay: $($status[1])"
        }
        Write-Host "Fault detection, persisted results, catalog manifest, and live overlay passed: $($status[1])"
        return
    }
    if ($status[1] -notmatch '\*\*(pending|running)\*\*') {
        throw "Unexpected inference status: $($status[1])"
    }
    Write-Host $status[1]
} while ([DateTimeOffset]::UtcNow -lt $deadline)
throw "Inference did not complete within $InferenceTimeoutSeconds seconds."
