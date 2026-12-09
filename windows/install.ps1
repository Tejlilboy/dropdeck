# Copies windows/ to %LOCALAPPDATA%\Dropdeck\app and (re)starts it from there.
# Running from the \\wsl.localhost share would keep the WSL VM (~1 GB) alive all the time.
# Run again after every change. -Startup also registers a logon task (Task Scheduler) that starts
# it 20 s after login and retries; the Startup folder proved unreliable while the GPU driver resets.
param([switch]$Startup)

$root = "$env:LOCALAPPDATA\Dropdeck"
$app = "$root\app"
$pyw = "$root\venv\Scripts\pythonw.exe"
if (-not (Test-Path $pyw)) { throw "Missing $pyw; create the venv first (see README.md)." }

if (Test-Path "$app\dropdeck.py") {
    & "$root\venv\Scripts\python.exe" "$app\dropdeck.py" --quit
    Start-Sleep -Milliseconds 800
}
robocopy $PSScriptRoot $app /MIR /XD __pycache__ packaging docs /XF install.ps1 uninstall.ps1 README.md requirements.txt /NFL /NDL /NJH /NJS /NP | Out-Null
Start-Process $pyw -ArgumentList "`"$app\dropdeck.py`""

if ($Startup) {
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $trigger.Delay = "PT20S"
    $action = New-ScheduledTaskAction -Execute $pyw -Argument "`"$app\dropdeck.py`"" -WorkingDirectory $app
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 5 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName "Dropdeck" -Trigger $trigger -Action $action -Settings $settings -Force | Out-Null
    Remove-Item "$([Environment]::GetFolderPath('Startup'))\Dropdeck.lnk" -ErrorAction SilentlyContinue
}
"Installed to $app"
