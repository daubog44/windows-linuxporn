# CachyWin v43 - Memory, on-demand service & background-task profile (single source of truth)
# Called by V36-PostBootFinalize (first boot, -StopNow), CachyWin-SelfHeal (after WU) and CachyWin-Maintenance (weekly).
# Writes C:\ProgramData\CachyWin\memprofile-last.json (read by Orbit).
#
# Why SysMain stays Automatic everywhere: the MMAgent cmdlets and the Memory Compression store are owned by
# SysMain. v36 disabled SysMain on SSD/NVMe, which (a) left memory compression OFF on real NVMe PCs and
# (b) made Disable-MMAgent fail silently, so ApplicationPreLaunch stayed True. Prefetch stays off on SSDs
# through EnablePrefetcher=0 + ApplicationLaunchPrefetching=False, so SysMain only costs ~5-15 MB.
param([switch]$StopNow)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$res = [ordered]@{
  version = '49.0'; at = (Get-Date).ToString('o'); systemDisk = ''; prefetcher = -1
  sysMain = ''; memoryCompression = $false; pageCombining = $false; preLaunch = $null; launchPrefetch = $null
  operationApi = $null; memCompProcess = $false; servicesChanged = @(); intelRstTrace = 'absent'; virtioRx = 'absent'; wlan = ''; notes = @()
}
function Set-Start([string]$name, [int]$start, [int]$delayed = -1) {
  $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$name"
  if (-not (Test-Path $k)) { return }
  $cur = (Get-ItemProperty -Path $k -Name Start -EA SilentlyContinue).Start
  if ($null -eq $cur -or [int]$cur -ne $start) {
    Set-ItemProperty -Path $k -Name Start -Value $start -Type DWord -Force -EA SilentlyContinue
    $script:res.servicesChanged += "$name=$cur->$start"
  }
  if ($delayed -eq 0) { Remove-ItemProperty -Path $k -Name DelayedAutostart -Force -EA SilentlyContinue }
  elseif ($delayed -eq 1) { Set-ItemProperty -Path $k -Name DelayedAutostart -Value 1 -Type DWord -Force -EA SilentlyContinue }
}

# 1) System disk type -> prefetcher (SysMain itself always Automatic)
try {
  $num = (Get-Partition -DriveLetter C -EA Stop | Select-Object -First 1).DiskNumber
  $pd = Get-PhysicalDisk -EA SilentlyContinue | Where-Object { [string]$_.DeviceId -eq [string]$num } | Select-Object -First 1
  $isHdd = ($pd -and ($pd.MediaType -eq 'HDD' -or ([int64]$pd.SpindleSpeed -gt 0 -and [int64]$pd.SpindleSpeed -lt 100000)))
  $res.systemDisk = "$($pd.FriendlyName) / $($pd.MediaType) / $($pd.BusType) / rpm=$($pd.SpindleSpeed)"
} catch { $isHdd = $false; $res.notes += "disk ERR: $($_.Exception.Message)" }
$pf = if ($isHdd) { 2 } else { 0 }
& reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters' /v EnablePrefetcher /t REG_DWORD /d $pf /f 2>$null | Out-Null
$res.prefetcher = $pf
Set-Start 'SysMain' 2 0
& sc.exe config SysMain start= auto 2>&1 | Out-Null
try { Start-Service SysMain -EA Stop } catch { $res.notes += "SysMain start ERR: $($_.Exception.Message)" }
for ($i = 0; $i -lt 20 -and (Get-Service SysMain -EA SilentlyContinue).Status -ne 'Running'; $i++) { Start-Sleep -Seconds 1 }
$res.sysMain = (Get-Service SysMain -EA SilentlyContinue | ForEach-Object { "$($_.Status)/$($_.StartType)" })

# 2) MMAgent - one switch per call: a multi-switch Disable-MMAgent aborts on the first failing feature
# Disable-MMAgent returns "The request is not supported" for a feature that is already off: errors are kept
# only when the read-back state is not the wanted one.
$mmErr = @{}
foreach ($op in @(
  @('MemoryCompression', { Enable-MMAgent -MemoryCompression -EA Stop }),
  @('PageCombining', { Enable-MMAgent -PageCombining -EA Stop }),
  @('ApplicationPreLaunch', { Disable-MMAgent -ApplicationPreLaunch -EA Stop }),
  @('OperationAPI', { Disable-MMAgent -OperationAPI -EA Stop }),
  @('ApplicationLaunchPrefetching', { Disable-MMAgent -ApplicationLaunchPrefetching -EA Stop })
)) { try { & $op[1] } catch { $mmErr[$op[0]] = $_.Exception.Message.Trim() } }
try {
  $mm = Get-MMAgent -EA Stop
  $res.memoryCompression = [bool]$mm.MemoryCompression; $res.pageCombining = [bool]$mm.PageCombining
  $res.preLaunch = [bool]$mm.ApplicationPreLaunch; $res.launchPrefetch = [bool]$mm.ApplicationLaunchPrefetching
  $res.operationApi = [bool]$mm.OperationAPI
  $want = @{ MemoryCompression = $true; PageCombining = $true; ApplicationPreLaunch = $false; OperationAPI = $false; ApplicationLaunchPrefetching = $false }
  foreach ($k in $mmErr.Keys) { if ([bool]$mm.$k -ne $want[$k]) { $res.notes += "MMAgent $k=$($mm.$k): $($mmErr[$k])" } }
} catch { $res.notes += "Get-MMAgent ERR: $($_.Exception.Message)" }
# The store process appears once the first pages are compressed; it is created at boot when compression is on.
$res.memCompProcess = [bool](Get-Process -Name 'Memory Compression' -EA SilentlyContinue)

# v46: Spooler stays Automatic (Delayed Start), never on-demand: printing works without toggles (0 MB until first
# print request, then the service stays loaded). SysMain stays Automatic too (Memory Compression, see header).
Set-Start 'Spooler' 2 1
# 3) On-demand services (RAM at idle). Started by their client when needed:
#    vmms      -> Orbit "Avvia Hyper-V" / Hyper-V Manager after `net start vmms` (WSL2/Docker use vmcompute, not vmms)
#    WSLService-> COM-activated by wsl.exe        ssh-agent -> started by `ssh-add`/Start-Service when keys are used
#    ShellHWDetection -> AutoPlay only (removable media still mount and open normally)
foreach ($s in @('vmms', 'WSLService', 'ssh-agent', 'ShellHWDetection')) {
  Set-Start $s 3 0
  if ($StopNow) { & sc.exe stop $s 2>&1 | Out-Null }
}
# v43: WSL a riposo si spegne da solo (docs/SERVICES.md). Gira come l'utente collegato, perche' le distribuzioni sono sue; se WSL
# e' spento il controllo finisce subito. Minuti in Orbit, Ottimizzazioni. XML: solo cosi' il gruppo Users vale in ogni lingua
try {
  $orbit = 'C:\Program Files\CachyWin\orbit.exe'
  if (Test-Path $orbit) {
    $xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Spegne WSL quando nessuno lo usa (Orbit)</Description></RegistrationInfo>
  <Triggers><LogonTrigger><Repetition><Interval>PT5M</Interval></Repetition><Delay>PT5M</Delay></LogonTrigger></Triggers>
  <Principals><Principal id="A"><GroupId>S-1-5-32-545</GroupId><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT2M</ExecutionTimeLimit><Hidden>true</Hidden></Settings>
  <Actions Context="A"><Exec><Command>$orbit</Command><Arguments>--wsl-idle</Arguments></Exec></Actions>
</Task>
"@
    Register-ScheduledTask -TaskName 'CachyWin-WslIdle' -Xml $xml -Force -EA Stop | Out-Null
  }
} catch { $res.notes += "WslIdle task ERR: $($_.Exception.Message)" }
# Never used on a desktop LTSC install (reasons and how to undo: docs/SERVICES.md); trigger-start only, so 0 MB at
# idle but no surprise wakeups. v46: Windows Security Center (wscsvc + SecurityHealthService) is off too:
# Defender is absent, the Security app was removed, Orbit Sicurezza shows the firewall state.
foreach ($s in @('WalletService', 'PhoneSvc', 'SmsRouter', 'perceptionsimulation', 'WSAIFabricSvc', 'McpManagementService', 'workfolderssvc', 'RetailDemo',
                 'WpcMonSvc', 'NaturalAuthentication', 'AssignedAccessManagerSvc', 'SEMgrSvc', 'PushToInstall', 'wscsvc', 'SecurityHealthService')) {
  Set-Start $s 4
}
foreach ($s in @('wscsvc', 'SecurityHealthService')) { & sc.exe stop $s 2>&1 | Out-Null }

# v48: the Intel VMD driver of the v47 pack (iaStorVD.inf, [etw_rst_addreg]) registers a boot trace session on EVERY PC,
# VMD or not: 2 x 5000 KB of nonpaged pool, memory-only, readable just from a kernel dump. The driver works without it.
# Start=0 is honoured at the next boot; -StopNow frees the memory at once. Undo: Start=1 and reboot (docs/RAM.md).
$rst = 'HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\IntelRST'
if (Test-Path $rst) {
  try {
    if ((Get-ItemProperty -Path $rst -Name Start -EA SilentlyContinue).Start -ne 0) { Set-ItemProperty -Path $rst -Name Start -Value 0 -Type DWord -Force -EA Stop }
    if ($StopNow) { & logman.exe stop IntelRST -ets 2>&1 | Out-Null }
    $res.intelRstTrace = "Start=$((Get-ItemProperty -Path $rst -Name Start).Start)"
  } catch { $res.intelRstTrace = 'error'; $res.notes += "IntelRST trace ERR: $($_.Exception.Message)" }
}

# v49: VirtIO network card (KVM/Proxmox VMs only, physical PCs have no such key). By default netkvm takes 1024 receive buffers
# of 64 KB = 64 MB of nonpaged pool (tag HalD). With mergeable buffers they are 4 KB pages: same queue, 60 MB less.
# Supported driver option (Device Manager, "Mergeable Rx Buffers"). Applied at the next boot, the network is never
# restarted here. Undo: docs/RAM.md.
try {
  $rx = @()
  foreach ($k in @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}' -EA SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' })) {
    if ("$($k.GetValue('MatchingDeviceId'))" -notlike 'pci\ven_1af4*' -or $null -eq $k.GetValue('MergeableBuffers')) { continue }
    if ("$($k.GetValue('MergeableBuffers'))" -ne '1') { Set-ItemProperty -Path $k.PSPath -Name MergeableBuffers -Value '1' -Type String -Force -EA Stop }
    $rx += "$($k.PSChildName)=1"
  }
  if ($rx.Count) { $res.virtioRx = $rx -join ',' }
} catch { $res.virtioRx = 'error'; $res.notes += "VirtIO RX ERR: $($_.Exception.Message)" }

# 4) Wi-Fi: WlanSvc Manual has no start trigger, so a laptop would boot without Wi-Fi. Automatic when a
#    wireless adapter exists (universal ISO), untouched (Manual) on wired-only PCs and VMs.
try {
  $wifi = @(Get-NetAdapter -Physical -EA SilentlyContinue | Where-Object { $_.NdisPhysicalMedium -eq 9 -or $_.PhysicalMediaType -match '802\.11|Wireless' })
  if ($wifi.Count -gt 0) {
    Set-Start 'WlanSvc' 2 0
    & sc.exe config WlanSvc start= auto 2>&1 | Out-Null
    Start-Service WlanSvc -EA SilentlyContinue
    $res.wlan = "wifi=$($wifi.Count) -> " + (Get-Service WlanSvc | ForEach-Object { "$($_.Status)/$($_.StartType)" })
  } else { $res.wlan = 'no wireless adapter (WlanSvc left as is)' }
} catch { $res.notes += "WLAN ERR: $($_.Exception.Message)" }

# 5) v38: background scheduled tasks for features this ISO removed or never uses (cloud sync/restore, Store
#    push-install/app scans, Family Safety, Device Directory, EDP/WIP, telemetry). Each wakes the machine,
#    spawns hosts and dirties pages over time. Kept on purpose: Windows Update/USO, time sync, licensing (SPP),
#    TPM, certificates, Defrag/TRIM, StorageSense, WinRE, WWAN/Wi-Fi, Location, printing cleanup, servicing.
#    Disabled (not deleted), so `Enable-ScheduledTask` restores any of them; WU may re-enable a few after a CU,
#    which is why SelfHeal/Maintenance call this profile again.
$res.tasksDisabled = 0; $res.tasksMissing = 0; $res.tasksOrphan = 0
# v39: one full enumeration (~1 s) before and one after. Get-ScheduledTask by name costs ~1.4 s per call, and two
# calls per task took ~2 min of the first-boot finalizer (and of every self-heal/maintenance run).
function Get-TaskStates {
  $m = @{}
  foreach ($x in @(Get-ScheduledTask -EA SilentlyContinue)) { $m[$x.TaskPath + $x.TaskName] = [string]$x.State }
  $m
}
$before = Get-TaskStates
$present = @()
foreach ($t in @(
  '\Microsoft\Windows\Shell\FamilySafetyMonitor', '\Microsoft\Windows\Shell\FamilySafetyRefreshTask',
  '\Microsoft\Windows\Shell\ThemesSyncedImageDownload', '\Microsoft\Windows\Shell\UpdateUserPictureTask',
  '\Microsoft\Windows\Sustainability\SustainabilityTelemetry', '\Microsoft\Windows\Sustainability\PowerGridForecastTask',
  '\Microsoft\Windows\CloudRestore\Backup', '\Microsoft\Windows\CloudRestore\Restore',
  '\Microsoft\Windows\AppListBackup\Backup', '\Microsoft\Windows\AppListBackup\BackupNonMaintenance',
  '\Microsoft\Windows\DeviceDirectoryClient\HandleCommand', '\Microsoft\Windows\DeviceDirectoryClient\HandleWnsCommand',
  '\Microsoft\Windows\DeviceDirectoryClient\IntegrityCheck', '\Microsoft\Windows\DeviceDirectoryClient\LocateCommandUserSession',
  '\Microsoft\Windows\DeviceDirectoryClient\RegisterDeviceAccountChange', '\Microsoft\Windows\DeviceDirectoryClient\RegisterDevicePolicyChange',
  '\Microsoft\Windows\DeviceDirectoryClient\RegisterDeviceProtectionStateChanged', '\Microsoft\Windows\DeviceDirectoryClient\RegisterDeviceSettingChange',
  '\Microsoft\Windows\DeviceDirectoryClient\RegisterUserDevice',
  '\Microsoft\Windows\Device Information\Device', '\Microsoft\Windows\Device Information\Device User',
  '\Microsoft\Windows\Flighting\OneSettings\RefreshCache', '\Microsoft\Windows\RetailDemo\CleanupOfflineContent',
  '\Microsoft\Windows\PushToInstall\LoginCheck', '\Microsoft\Windows\PushToInstall\Registration',
  '\Microsoft\Windows\InstallService\ScanForUpdates', '\Microsoft\Windows\InstallService\ScanForUpdatesAsUser',
  '\Microsoft\Windows\InstallService\SmartRetry', '\Microsoft\Windows\InstallService\RestoreDevice',
  '\Microsoft\Windows\UpdateOrchestrator\StartOobeAppsScan_LicenseAccepted',
  '\Microsoft\Windows\ConsentUX\UnifiedConsent\UnifiedConsentSyncTask', '\Microsoft\Windows\Security\Pwdless\IntelligentPwdlessTask',
  '\Microsoft\Windows\International\Synchronize Language Settings', '\Microsoft\Windows\input\syncpensettings',
  '\Microsoft\Windows\PerformanceTrace\RequestTrace', '\Microsoft\Windows\DiskFootprint\Diagnostics',
  '\Microsoft\Windows\EDP\EDP App Launch Task', '\Microsoft\Windows\EDP\EDP Auth Task',
  '\Microsoft\Windows\EDP\EDP Inaccessible Credentials Task', '\Microsoft\Windows\EDP\StorageCardEncryption Task',
  '\Microsoft\Windows\AppID\EDP Policy Manager', '\Microsoft\Windows\RemoteAssistance\RemoteAssistanceTask',
  '\Microsoft\Windows\Printing\EduPrintProv', '\Microsoft\Windows\Maps\MapsUpdateTask', '\Microsoft\Windows\Maps\MapsToastTask'
)) {
  $i = $t.LastIndexOf('\'); $path = $t.Substring(0, $i + 1); $name = $t.Substring($i + 1)
  if (-not $before.ContainsKey($t)) { $res.tasksMissing++; continue }
  if ($before[$t] -ne 'Disabled') {
    try { Disable-ScheduledTask -TaskPath $path -TaskName $name -EA Stop | Out-Null }
    catch {
      # Orphans: still in the TaskCache but their XML (and the Store service behind them) was removed by ReviOS.
      if ($_.Exception.Message -match 'cannot find the path|0x80070003') { $res.tasksOrphan++; continue }
      $res.notes += "task $t : $($_.Exception.Message.Trim())"
    }
  }
  $present += $t
}
$after = Get-TaskStates
$res.tasksDisabled = @($present | Where-Object { $after[$_] -eq 'Disabled' }).Count
$res.tasksEnabledTotal = @($after.Values | Where-Object { $_ -ne 'Disabled' }).Count

try { $res | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $root 'memprofile-last.json') -Encoding UTF8 -Force } catch {}
$res
