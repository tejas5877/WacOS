# Reverts all HKLM/HKCU/bcdedit/service optimizations from the pre-tuning backup in backups\pc-tuning.
$ErrorActionPreference = 'Continue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit 0
}

$bkDir = Join-Path $env:LOCALAPPDATA 'Programs\WacOS\backups\pc-tuning'
if (Test-Path $bkDir) {
    Get-ChildItem $bkDir -Filter '*.reg' | ForEach-Object {
        reg import $_.FullName 2>$null | Out-Null
        Write-Host "Imported $($_.Name)"
    }
}
try { Enable-MMAgent -MemoryCompression -ErrorAction SilentlyContinue } catch {}
bcdedit /set hypervisorlaunchtype auto 2>$null | Out-Null
bcdedit /deletevalue disabledynamictick 2>$null | Out-Null
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 5
powercfg /setactive SCHEME_CURRENT
foreach ($svc in @('SysMain')) {
    Set-Service -Name $svc -StartupType Automatic -ErrorAction SilentlyContinue
    Start-Service -Name $svc -ErrorAction SilentlyContinue
}
Write-Host 'Reverted PC tuning optimizations. Reboot to finish restoring kernel/VBS settings.'
pause
