#Requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Deep,
    [switch]$NoStandby,
    [switch]$Services,
    [switch]$Tweaks,
    [switch]$Restore
)

$ErrorActionPreference = 'SilentlyContinue'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $a = @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$PSCommandPath`"")
    if ($Deep) { $a += '-Deep' }
    if ($NoStandby) { $a += '-NoStandby' }
    if ($Services) { $a += '-Services' }
    if ($Tweaks) { $a += '-Tweaks' }
    if ($Restore) { $a += '-Restore' }
    Start-Process powershell -Verb RunAs -ArgumentList $a
    exit
}

function Get-FreeMB { [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1KB) }

function HR($b) {
    if ($b -ge 1GB) { '{0:N2} GB' -f ($b/1GB) }
    elseif ($b -ge 1MB) { '{0:N1} MB' -f ($b/1MB) }
    else { '{0:N0} KB' -f ($b/1KB) }
}

function Clear-Paths {
    param([string[]]$Paths)
    $freed = 0
    foreach ($p in $Paths) {
        if (-not (Test-Path $p)) { continue }
        Get-ChildItem -LiteralPath $p -Force -Recurse -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | ForEach-Object {
            $sz = if ($_.PSIsContainer) { 0 } else { $_.Length }
            try { Remove-Item -LiteralPath $_.FullName -Force -Recurse -ErrorAction Stop; $freed += $sz } catch {}
        }
    }
    $freed
}

Write-Host ""
Write-Host "  ================================================" -ForegroundColor Magenta
Write-Host "       _   _  ___ _____ _   _ ___ _   _  ____"     -ForegroundColor Magenta
Write-Host "      | \ | |/ _ \_   _| | | |_ _| \ | |/ ___|"    -ForegroundColor Magenta
Write-Host "      |  \| | | | || | | |_| || ||  \| | |  _"     -ForegroundColor Magenta
Write-Host "      | |\  | |_| || | |  _  || || |\  | |_| |"    -ForegroundColor Magenta
Write-Host "      |_| \_|\___/ |_| |_| |_|___|_| \_|\____|"    -ForegroundColor Magenta
Write-Host "  ================================================" -ForegroundColor Magenta
Write-Host "        Вырезать лишний мусор       автор: " -ForegroundColor DarkGray -NoNewline
Write-Host "Nothing" -ForegroundColor White
Write-Host "        Discord: " -ForegroundColor DarkGray -NoNewline
Write-Host "onlyparanoia" -ForegroundColor Cyan
Write-Host "  ================================================" -ForegroundColor Magenta
Write-Host ""

$junkSvc = @{
    'DiagTrack'        = 'Automatic'
    'dmwappushservice' = 'Manual'
    'MapsBroker'       = 'Automatic'
    'RetailDemo'       = 'Manual'
    'Fax'              = 'Manual'
    'RemoteRegistry'   = 'Disabled'
    'WMPNetworkSvc'    = 'Manual'
    'XblAuthManager'   = 'Manual'
    'XblGameSave'      = 'Manual'
    'XboxGipSvc'       = 'Manual'
    'XboxNetApiSvc'    = 'Manual'
    'WSearch'          = 'Automatic'
    'WerSvc'           = 'Manual'
    'PcaSvc'           = 'Automatic'
    'lfsvc'            = 'Manual'
    'WbioSrvc'         = 'Manual'
    'SCardSvr'         = 'Manual'
    'ScDeviceEnum'     = 'Manual'
    'SensorService'    = 'Manual'
    'SensrSvc'         = 'Manual'
    'SensorDataService'= 'Manual'
    'AJRouter'         = 'Manual'
    'TrkWks'           = 'Automatic'
    'wisvc'            = 'Manual'
    'DPS'              = 'Automatic'
    'WdiServiceHost'   = 'Manual'
    'WdiSystemHost'    = 'Manual'
    'PrintNotify'      = 'Manual'
    'Spooler'          = 'Automatic'
}
$teleTasks = @(
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
    '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
    '\Microsoft\Windows\Application Experience\StartupAppTask',
    '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
    '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
    '\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask',
    '\Microsoft\Windows\Autochk\Proxy',
    '\Microsoft\Windows\Feedback\Siuf\DmClient',
    '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload'
)

$mm = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
$regTweaks = @(
    @{P=$mm; N='SystemResponsiveness'; T='DWord'; On=10; Off=20},
    @{P=$mm; N='NetworkThrottlingIndex'; T='DWord'; On=0xffffffff; Off=10},
    @{P="$mm\Tasks\Games"; N='Priority'; T='DWord'; On=6; Off=2},
    @{P="$mm\Tasks\Games"; N='Scheduling Category'; T='String'; On='High'; Off='Medium'},
    @{P="$mm\Tasks\Games"; N='SFIO Priority'; T='String'; On='High'; Off='Normal'},
    @{P='HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'; N='PowerThrottlingOff'; T='DWord'; On=1; Off=0},
    @{P='HKCU:\System\GameConfigStore'; N='GameDVR_Enabled'; T='DWord'; On=0; Off=1},
    @{P='HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'; N='AllowGameDVR'; T='DWord'; On=0; Off=1},
    @{P='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects'; N='VisualFXSetting'; T='DWord'; On=2; Off=0},
    @{P='HKCU:\Control Panel\Desktop'; N='MenuShowDelay'; T='String'; On='0'; Off='400'},
    @{P='HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'; N='Enabled'; T='DWord'; On=0; Off=1},
    @{P='HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'; N='EnableVirtualizationBasedSecurity'; T='DWord'; On=0; Off=1}
)

function Set-Reg($list, $field) {
    foreach ($r in $list) {
        if (-not (Test-Path $r.P)) { New-Item -Path $r.P -Force | Out-Null }
        New-ItemProperty -Path $r.P -Name $r.N -Value $r[$field] -PropertyType $r.T -Force | Out-Null
    }
}

if (-not ($Deep -or $NoStandby -or $Services -or $Tweaks -or $Restore)) {
    Write-Host "  [1] Полная оптимизация   (чистка + глубокая + деблоат + твики)" -ForegroundColor White
    Write-Host "  [2] Лёгкая оптимизация   (только чистка)" -ForegroundColor White
    Write-Host "  [3] Откатить всё         (вернуть как было)" -ForegroundColor White
    Write-Host ""
    $choice = Read-Host "  Выбор"
    Write-Host ""
    switch ($choice) {
        '1' { $Deep = $true; $Services = $true; $Tweaks = $true }
        '2' { }
        '3' { $Restore = $true }
        default { Write-Host "  Отменено." -ForegroundColor DarkGray; Read-Host "Нажмите Enter для выхода"; exit }
    }
}

if ($Restore) {
    Write-Host "[*] Restoring services + tasks..." -ForegroundColor Cyan
    foreach ($s in $junkSvc.Keys) { Set-Service -Name $s -StartupType $junkSvc[$s] -ErrorAction SilentlyContinue }
    foreach ($t in $teleTasks) { Enable-ScheduledTask -TaskPath (Split-Path $t)'\' -TaskName (Split-Path $t -Leaf) -ErrorAction SilentlyContinue | Out-Null }
    Set-Reg $regTweaks 'Off'
    powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
    Write-Host "Restored. Exit." -ForegroundColor Green
    Read-Host "Press Enter to exit"; exit
}

$startFree = Get-FreeMB
$disk = 0

Write-Host "[1/7] Temp files..." -ForegroundColor Cyan
$tmp = @(
    $env:TEMP,
    "$env:LOCALAPPDATA\Temp",
    "$env:SystemRoot\Temp",
    "$env:SystemRoot\Prefetch",
    "$env:LOCALAPPDATA\Microsoft\Windows\WER",
    "$env:ProgramData\Microsoft\Windows\WER",
    "$env:LOCALAPPDATA\Microsoft\Windows\INetCache",
    "$env:LOCALAPPDATA\CrashDumps",
    "$env:SystemRoot\Logs\CBS"
)
$disk += Clear-Paths $tmp

Write-Host "[2/7] Recycle Bin + DNS + thumbnails..." -ForegroundColor Cyan
Clear-RecycleBin -Force -ErrorAction SilentlyContinue
Clear-DnsClientCache -ErrorAction SilentlyContinue
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
$disk += Clear-Paths @("$env:LOCALAPPDATA\Microsoft\Windows\Explorer\thumbcache_*.db","$env:LOCALAPPDATA\Microsoft\Windows\Explorer")
Start-Process explorer

Write-Host "[3/7] Windows Update / Delivery Optimization cache..." -ForegroundColor Cyan
if ($Deep) {
    Stop-Service wuauserv -Force -ErrorAction SilentlyContinue
    Stop-Service bits -Force -ErrorAction SilentlyContinue
    Stop-Service dosvc -Force -ErrorAction SilentlyContinue
    $disk += Clear-Paths @(
        "$env:SystemRoot\SoftwareDistribution\Download",
        "$env:SystemRoot\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache"
    )
    Start-Service wuauserv -ErrorAction SilentlyContinue
    Start-Service bits -ErrorAction SilentlyContinue
}

$sig = @'
using System;
using System.Runtime.InteropServices;
public class Mem {
    [DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h);
    [DllImport("ntdll.dll")] static extern int NtSetSystemInformation(int c, ref int i, int l);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr h, int a, out IntPtr t);
    [DllImport("advapi32.dll", SetLastError=true)] static extern bool LookupPrivilegeValue(string s, string n, out long l);
    [DllImport("advapi32.dll", SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref TP p, int l, IntPtr pp, IntPtr rl);
    [StructLayout(LayoutKind.Sequential, Pack=4)] struct TP { public int Count; public long Luid; public int Attr; }
    static void Priv() {
        IntPtr t; OpenProcessToken(GetCurrentProcess(), 0x28, out t);
        long luid; LookupPrivilegeValue(null, "SeProfileSingleProcessPrivilege", out luid);
        TP tp = new TP(); tp.Count = 1; tp.Luid = luid; tp.Attr = 0x2;
        AdjustTokenPrivileges(t, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
    }
    public static int Run(int cmd) { Priv(); return NtSetSystemInformation(0x50, ref cmd, sizeof(int)); }
}
'@
Add-Type -TypeDefinition $sig -ErrorAction SilentlyContinue

Write-Host "[5/7] Trimming process working sets..." -ForegroundColor Cyan
Get-Process | ForEach-Object {
    try { [Mem]::EmptyWorkingSet($_.Handle) | Out-Null } catch {}
}

if (-not $NoStandby) {
    Write-Host "[6/7] Flushing modified + purging standby list..." -ForegroundColor Cyan
    [Mem]::Run(3) | Out-Null
    [Mem]::Run(2) | Out-Null
    [Mem]::Run(4) | Out-Null
    [Mem]::Run(5) | Out-Null
} else {
    Write-Host "[6/7] Standby purge skipped" -ForegroundColor DarkGray
}

if ($Services) {
    Write-Host "[*] Disabling junk services (-> Manual) + telemetry tasks + High Performance..." -ForegroundColor Cyan
    $skip = @('WSearch','RemoteRegistry')
    if (@(Get-Printer -ErrorAction SilentlyContinue).Count -gt 0) { $skip += 'Spooler'; $skip += 'PrintNotify' }
    foreach ($s in $junkSvc.Keys) {
        if ($skip -contains $s) { continue }
        Stop-Service -Name $s -Force -ErrorAction SilentlyContinue
        Set-Service -Name $s -StartupType Manual -ErrorAction SilentlyContinue
    }
    foreach ($t in $teleTasks) {
        Disable-ScheduledTask -TaskPath (Split-Path $t)'\' -TaskName (Split-Path $t -Leaf) -ErrorAction SilentlyContinue | Out-Null
    }
    powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
}

if ($Tweaks) {
    Write-Host "[*] Applying registry tweaks + Ultimate Performance..." -ForegroundColor Cyan
    Set-Reg $regTweaks 'On'
    $up = (powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61) 2>$null
    $g = ([regex]'[0-9a-fA-F-]{36}').Match([string]$up).Value
    if ($g) { powercfg /setactive $g }
    Write-Host "    VBS/Memory Integrity off - нужен ПЕРЕЗАГРУЗ для эффекта." -ForegroundColor Yellow
}

Write-Host "[7/7] Component store cleanup..." -ForegroundColor Cyan
if ($Deep) {
    Start-Process dism -ArgumentList '/Online','/Cleanup-Image','/StartComponentCleanup' -Wait -WindowStyle Hidden
}

Start-Sleep -Seconds 1
$endFree = Get-FreeMB
$gpu = (Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage' -ErrorAction SilentlyContinue).CounterSamples |
    Measure-Object CookedValue -Sum | Select-Object -ExpandProperty Sum

Write-Host ""
Write-Host "==================== DONE ====================" -ForegroundColor Green
Write-Host ("Disk freed:   {0}" -f (HR $disk)) -ForegroundColor Yellow
Write-Host ("RAM free was: {0} MB" -f $startFree)
Write-Host ("RAM free now: {0} MB" -f $endFree)
Write-Host ("RAM reclaimed:{0} MB" -f ($endFree - $startFree)) -ForegroundColor Yellow
if ($gpu) { Write-Host ("VRAM in use:  {0}" -f (HR $gpu)) }
Write-Host "VRAM cannot be force-flushed by the OS; close GPU apps to release it." -ForegroundColor DarkGray
Write-Host "=============================================" -ForegroundColor Green

Write-Host ""
Write-Host "Top RAM:" -ForegroundColor Cyan
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 6 |
    Format-Table @{l='Name';e={$_.Name}}, @{l='RAM';e={HR $_.WorkingSet64}} -AutoSize
Write-Host "Top CPU (total time):" -ForegroundColor Cyan
Get-Process | Sort-Object CPU -Descending | Select-Object -First 6 |
    Format-Table @{l='Name';e={$_.Name}}, @{l='CPU(s)';e={[math]::Round($_.CPU)}} -AutoSize

if (-not $Deep) { Write-Host "Tip: -Deep (DISM+WU), -Services (debloat), -Restore (rollback)." -ForegroundColor DarkGray }
Write-Host ""
Write-Host "  ГОТОВО. Возможны кратковременные лаги 10-15 секунд." -ForegroundColor Green
Write-Host ""
Read-Host "Press Enter to exit"
