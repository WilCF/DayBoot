$ErrorActionPreference = "SilentlyContinue"
$TaskName = "DayBootMorningGate"
Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
Write-Host "Removed Windows logon task '$TaskName'."
