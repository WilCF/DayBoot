param(
  [switch]$Kiosk,
  [string]$HubUrl = "",
  [int]$Port = 41777,
  [string]$DataDir = ""
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$Cli = Join-Path $RepoRoot "packages\dayboot-mcp\src\cli.mjs"

if (-not $HubUrl) {
  $HubUrl = "http://127.0.0.1:$Port"
  $healthy = $false
  try {
    $res = Invoke-RestMethod -Uri "$HubUrl/api/health" -TimeoutSec 1
    if ($res.ok) { $healthy = $true }
  } catch { }

  if (-not $healthy) {
    $nodeArgs = @($Cli, "serve", "--host", "127.0.0.1", "--port", "$Port")
    if ($DataDir) { $nodeArgs += @("--dir", $DataDir) }
    Start-Process -FilePath "node" -ArgumentList $nodeArgs -WindowStyle Hidden
    Start-Sleep -Milliseconds 600
  }
}

$targetUrl = "$HubUrl/?view=boot"
$browserArgs = if ($Kiosk) { @("--kiosk", $targetUrl, "--edge-kiosk-type=fullscreen") } else { @("--app=$targetUrl") }

$edge = @(
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

$chrome = @(
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LocalAppData\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if ($edge) {
  Start-Process -FilePath $edge -ArgumentList $browserArgs
} elseif ($chrome) {
  $chromeArgs = if ($Kiosk) { @("--kiosk", $targetUrl) } else { @("--app=$targetUrl") }
  Start-Process -FilePath $chrome -ArgumentList $chromeArgs
} else {
  Start-Process $targetUrl
}
