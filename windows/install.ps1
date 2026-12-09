# Copies windows/ to %LOCALAPPDATA%\clocksheet\app and (re)starts it from there.
# Running from the \\wsl.localhost share would keep the WSL VM (~1 GB) alive all the time.
# Run again after every change. -Startup also registers a logon task (Task Scheduler) that starts
# it 20 s after login and retries; the Startup folder proved unreliable while the GPU driver resets.
param([switch]$Startup)

$root = "$env:LOCALAPPDATA\clocksheet"
$app = "$root\app"
$pyw = "$root\venv\Scripts\pythonw.exe"
if (-not (Test-Path $pyw)) { throw "Missing $pyw; create the venv first (see README.md)." }

if (Test-Path "$app\clocksheet.py") {
    & "$root\venv\Scripts\python.exe" "$app\clocksheet.py" --quit
    Start-Sleep -Milliseconds 800
}
robocopy $PSScriptRoot $app /MIR /XD __pycache__ packaging /XF install.ps1 uninstall.ps1 README.md requirements.txt /NFL /NDL /NJH /NJS /NP | Out-Null
Start-Process $pyw -ArgumentList "`"$app\clocksheet.py`""

if ($Startup) {
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $trigger.Delay = "PT20S"
    $action = New-ScheduledTaskAction -Execute $pyw -Argument "`"$app\clocksheet.py`"" -WorkingDirectory $app
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 5 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName "Clock sheet" -Trigger $trigger -Action $action -Settings $settings -Force | Out-Null
    Remove-Item "$([Environment]::GetFolderPath('Startup'))\Clock sheet.lnk" -ErrorAction SilentlyContinue
}
"Installed to $app"
