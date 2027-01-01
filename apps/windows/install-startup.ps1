param(
  [switch]$Kiosk,
  [string]$HubUrl = "",
  [int]$Port = 41777
)

$ErrorActionPreference = "Stop"
$StartScript = Join-Path $PSScriptRoot "start-dayboot.ps1"
$TaskName = "DayBootMorningGate"

$argsList = @("-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", "`"$StartScript`"", "-Port", "$Port")
if ($Kiosk) { $argsList += "-Kiosk" }
if ($HubUrl) { $argsList += @("-HubUrl", "`"$HubUrl`"") }

$Action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument ($argsList -join " ")
$Trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Settings $Settings -Force | Out-Null
Write-Host "Registered Windows logon task '$TaskName'."
Write-Host "Run now with: powershell -ExecutionPolicy Bypass -File `"$StartScript`""
if ($HubUrl) { Write-Host "Connected to remote Hub: $HubUrl" }
