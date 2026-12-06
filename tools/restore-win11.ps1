# Emergency fallback: restores native Windows 11 shell/taskbar/WorkArea/desktop icons,
# OR restores the latest working custom WacOS backup with -RestoreCustom.
param([switch]$RestoreCustom, [switch]$NoExplorerRestart)
$ErrorActionPreference = 'Continue'

$inst = Join-Path $env:LOCALAPPDATA 'Programs\WacOS'
$bin = Join-Path $inst 'bin'
$cfg = Join-Path $env:APPDATA 'Shell'

# 1. Stop all WacOS processes
Get-Process WacOS* -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 600

if ($RestoreCustom) {
    $backupRoot = Join-Path $inst 'backups'
    $latest = Get-ChildItem $backupRoot -Directory -ErrorAction SilentlyContinue | Sort-Object CreationTime -Descending | Select-Object -First 1
    if ($latest) {
        Get-ChildItem (Join-Path $latest.FullName 'bin') -File -ErrorAction SilentlyContinue | ForEach-Object {
            Copy-Item $_.FullName (Join-Path $bin $_.Name) -Force
        }
        Get-ChildItem (Join-Path $latest.FullName 'tools') -File -ErrorAction SilentlyContinue | ForEach-Object {
            Copy-Item $_.FullName (Join-Path $inst "tools\$($_.Name)") -Force
        }
        Get-ChildItem (Join-Path $latest.FullName 'cfg') -File -ErrorAction SilentlyContinue | ForEach-Object {
            Copy-Item $_.FullName (Join-Path $cfg $_.Name) -Force
        }
        Write-Host "Restored custom WacOS backup from $($latest.Name)"
    } elseif (Test-Path (Join-Path $bin 'WacOSShell.exe.custom.bak')) {
        Copy-Item (Join-Path $bin 'WacOSShell.exe.custom.bak') (Join-Path $bin 'WacOSShell.exe') -Force
        Write-Host "Restored WacOSShell.exe.custom.bak"
    }
    if (Get-ScheduledTask -TaskName 'WacOS' -ErrorAction SilentlyContinue) {
        Start-ScheduledTask -TaskName 'WacOS'
    } else {
        Start-Process (Join-Path $bin 'WacOSShell.exe') -WorkingDirectory $bin
    }
    exit 0
}

# 2. Restore native Windows 11 WorkArea (reset reserved top/bottom bars)
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Win11WorkArea {
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfoW(uint uiAction, uint uiParam, IntPtr pvParam, uint fWinIni);
}
"@ -ErrorAction SilentlyContinue
[Win11WorkArea]::SystemParametersInfoW(0x002F, 0, [IntPtr]::Zero, 2) | Out-Null

# 3. Restore native Win11 Explorer/Taskbar/Desktop settings
$advPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
if (Test-Path $advPath) {
    Set-ItemProperty -Path $advPath -Name 'MMTaskbarEnabled' -Value 1 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $advPath -Name 'HideIcons' -Value 0 -Type DWord -ErrorAction SilentlyContinue
}
$winlogon = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
if (Test-Path $winlogon) {
    $sh = (Get-ItemProperty $winlogon -ErrorAction SilentlyContinue).Shell
    if ($sh -and $sh -match 'WacOS') {
        Remove-ItemProperty -Path $winlogon -Name 'Shell' -ErrorAction SilentlyContinue
    }
}

# 4. Restart Explorer so native Win11 taskbar, Alt+Tab, and desktop icons return cleanly
if (-not $NoExplorerRestart) {
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 600
    Start-Process explorer.exe
}

Write-Host 'Native Windows 11 shell, taskbar, WorkArea, and desktop icons restored.'
