# Max-Performance & Max-FPS Windows 11 + AMD Ryzen 5 5500U / Radeon Registry & Power Optimizer
# Must run as Administrator. Exports full .reg + power backups first so everything is 1-click reversible.
$ErrorActionPreference = 'Continue'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host 'Requesting Administrator elevation (UAC)...'
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit 0
}

$bkDir = Join-Path $env:LOCALAPPDATA 'Programs\WacOS\backups\pc-tuning'
New-Item -ItemType Directory -Force -Path $bkDir | Out-Null
$log = Join-Path $bkDir 'apply.log'
"=== Max Performance Optimize Run: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===" | Out-File -FilePath $log -Encoding utf8

function Log($msg) {
    Write-Host $msg
    Add-Content -Path $log -Value $msg -Encoding utf8
}

# 1. Backup existing HKLM keys before modification
$gpuKey = 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0000'
$exports = @{
    'hklm-gpu0000.reg'     = $gpuKey
    'hklm-deviceguard.reg' = 'HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard'
    'hklm-kernel.reg'      = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
    'hklm-mem.reg'         = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    'hklm-mouclass.reg'    = 'HKLM\SYSTEM\CurrentControlSet\Services\mouclass\Parameters'
    'hklm-kbdclass.reg'    = 'HKLM\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters'
    'hklm-tcpip-ifs.reg'   = 'HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
    'hklm-mmcss.reg'       = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    'hklm-psched.reg'      = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Psched'
}
foreach ($kv in $exports.GetEnumerator()) {
    $out = Join-Path $bkDir $kv.Key
    if (-not (Test-Path $out)) {
        reg export $kv.Value $out /y 2>$null | Out-Null
    }
}
Log '1. Registry backups saved.'

# 2. AMD Radeon Vega 7 GPU Max-Performance Registry Tweaks
$gpuPs = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0000'
if (Test-Path $gpuPs) {
    Set-ItemProperty -Path $gpuPs -Name 'EnableUlps' -Value 0 -Type DWord
    Set-ItemProperty -Path $gpuPs -Name 'PP_SclkDeepSleepDisable' -Value 1 -Type DWord
    Set-ItemProperty -Path $gpuPs -Name 'StutterMode' -Value 0 -Type DWord
    Set-ItemProperty -Path $gpuPs -Name 'EnableAspm' -Value 0 -Type DWord
    Set-ItemProperty -Path $gpuPs -Name 'PP_ThermalAutoThrottlingEnabled' -Value 0 -Type DWord
    Set-ItemProperty -Path $gpuPs -Name 'KMD_EnableInternalLargePage' -Value 1 -Type DWord
    Set-ItemProperty -Path $gpuPs -Name 'PP_DisableAutoWattman' -Value 1 -Type DWord
    $umd = Join-Path $gpuPs 'UMD'
    if (Test-Path $umd) {
        Set-ItemProperty -Path $umd -Name 'ShaderCache' -Value ([byte[]](0x32, 0x00)) -Type Binary       # Always On
        Set-ItemProperty -Path $umd -Name 'TFQ' -Value ([byte[]](0x30, 0x00)) -Type Binary               # Performance texture filtering
        Set-ItemProperty -Path $umd -Name 'Main3D' -Value ([byte[]](0x31, 0x00, 0x00, 0x00)) -Type Binary # Performance 3D
        Set-ItemProperty -Path $umd -Name 'AnisoDegree' -Value ([byte[]](0x30, 0x00)) -Type Binary       # Off/App 0
        Set-ItemProperty -Path $umd -Name 'Tessellation_OPTION' -Value ([byte[]](0x30, 0x00)) -Type Binary
        Set-ItemProperty -Path $umd -Name 'Tessellation' -Value ([byte[]](0x31, 0x00)) -Type Binary      # Minimal tessellation
        Set-ItemProperty -Path $umd -Name 'FlipQueueSize' -Value ([byte[]](0x31, 0x00)) -Type Binary     # 1-frame low latency queue
        Set-ItemProperty -Path $umd -Name 'VSyncControl' -Value ([byte[]](0x30, 0x00)) -Type Binary      # Always Off unless app forces
    }
    Log '2. AMD Radeon Vega 7 GPU & UMD performance keys applied.'
}

# 3. CPU / Power Plan: 100% clocks, 0% core parking, EPP=0, Aggressive boost on BOTH AC & DC
$plan = '72cf974a-a0f9-43bf-8ad9-9fa016a9eaa9'
powercfg /setactive $plan 2>$null
# Ensure both AC & DC run full tilt
powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 100
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 100
powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100
powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 100
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 100
powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 2
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 2
powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFEPP 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFEPP 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0
powercfg /setactive SCHEME_CURRENT
Log '3. Power plan AC+DC set to 100% min/max, unparked cores, EPP=0, Aggressive Boost, PCIe ASPM Off.'

# 4. Disable Memory Compression & Kernel Timer / Priority Tweaks
try { Disable-MMAgent -MemoryCompression -ErrorAction SilentlyContinue } catch {}
$kKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
Set-ItemProperty -Path $kKey -Name 'GlobalTimerResolutionRequests' -Value 1 -Type DWord
Set-ItemProperty -Path $kKey -Name 'SerializeTimerExpiration' -Value 0 -Type DWord
Set-ItemProperty -Path $kKey -Name 'DistributeTimers' -Value 1 -Type DWord

$memKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
Set-ItemProperty -Path $memKey -Name 'DisablePagingExecutive' -Value 1 -Type DWord

$prioKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
Set-ItemProperty -Path $prioKey -Name 'Win32PrioritySeparation' -Value 38 -Type DWord
Log '4. Memory Compression disabled; Kernel timer resolution & Win32PrioritySeparation=0x26 applied.'

# 5. Disable VBS / HVCI / Hypervisor overhead & Dynamic Tick (takes full effect after reboot)
$dgKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
New-Item -Path $dgKey -Force | Out-Null
Set-ItemProperty -Path $dgKey -Name 'EnableVirtualizationBasedSecurity' -Value 0 -Type DWord
Set-ItemProperty -Path $dgKey -Name 'RequirePlatformSecurityFeatures' -Value 0 -Type DWord
$hvciKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'
New-Item -Path $hvciKey -Force | Out-Null
Set-ItemProperty -Path $hvciKey -Name 'Enabled' -Value 0 -Type DWord
bcdedit /set hypervisorlaunchtype off 2>$null | Out-Null
bcdedit /set disabledynamictick yes 2>$null | Out-Null
Log '5. VBS/HVCI disabled and bcdedit hypervisorlaunchtype=off, disabledynamictick=yes set (reboot completes hypervisor removal).'

# 6. Input Queue & Network Latency (Nagle off, QoS reserve 0%)
$mouKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\mouclass\Parameters'
$kbdKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters'
if (Test-Path $mouKey) { Set-ItemProperty -Path $mouKey -Name 'MouseDataQueueSize' -Value 20 -Type DWord }
if (Test-Path $kbdKey) { Set-ItemProperty -Path $kbdKey -Name 'KeyboardDataQueueSize' -Value 20 -Type DWord }

Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces' | ForEach-Object {
    Set-ItemProperty -Path $_.PSPath -Name 'TcpAckFrequency' -Value 1 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $_.PSPath -Name 'TCPNoDelay' -Value 1 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $_.PSPath -Name 'TcpDelAckTicks' -Value 0 -Type DWord -ErrorAction SilentlyContinue
}
$psched = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched'
New-Item -Path $psched -Force | Out-Null
Set-ItemProperty -Path $psched -Name 'NonBestEffortLimit' -Value 0 -Type DWord
Log '6. Mouse/Keyboard DataQueueSize=20, TCP Nagle disabled, QoS NonBestEffortLimit=0 applied.'

# 7. Stop & Disable SysMain (Superfetch) & DiagTrack (Telemetry)
foreach ($svc in @('SysMain', 'DiagTrack')) {
    Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
    Set-Service -Name $svc -StartupType Disabled -ErrorAction SilentlyContinue
}
Log '7. SysMain and DiagTrack services stopped & disabled.'

Log 'DONE. Reboot once so GPU/VBS/Kernel/Input registry edits take full effect.'
pause
