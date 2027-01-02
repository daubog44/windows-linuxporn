# CachyWin v36 - Event-driven Self-Healing (WindowsUpdateClient Event ID 19 / 43)
# Triggered by scheduled task CachyWin-SelfHeal-WU. Re-applies policies, service profile and
# AutoLogger locks after monthly cumulative updates; writes C:\ProgramData\CachyWin\selfheal-last.json
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
$logDir = 'C:\Windows\Logs'
$log = Join-Path $logDir 'CachyWin-SelfHeal.log'
$stateFile = Join-Path $root 'selfheal-last.json'
New-Item -ItemType Directory -Force -Path $root, $logDir | Out-Null
function W([string]$m) {
  $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
  Add-Content -Path $log -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
  Write-Host $line
}
$start = Get-Date
$res = [ordered]@{
  version = '1.0'; task = 'CachyWin-SelfHeal-WU'; trigger = 'WindowsUpdateClient Event ID 19/43'
  startedAt = $start.ToString('o'); finishedAt = $null; durationSec = 0
  policiesReapplied = $false; policiesCount = 0; lgpoRc = -1
  servicesChecked = @(); servicesRestored = @(); autologgersRelocked = $false; memoryProfile = $null; updateTaskRestored = $false; tcpProviderFixed = $false; systemSlim = $null; helium = ''; printToPdf = ''
  status = 'ok'; notes = @()
}
W "=== CachyWin-SelfHeal START ==="

# 1) Re-apply critical registry policies directly (defence in depth, independent of LGPO)
$policies = @(
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'ExcludeWUDriversInQualityUpdates', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'ExcludeWUDriversInQualityUpdate', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'TargetReleaseVersion', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'ProductVersion', 'REG_SZ', 'Windows 11'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate', 'TargetReleaseVersionInfo', 'REG_SZ', '24H2'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU', 'NoAutoUpdate', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Microsoft\EdgeUpdate', 'DoNotUpdateToEdgeWithChromium', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Microsoft\EdgeUpdate', 'InstallDefault', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Microsoft\EdgeUpdate', 'UpdateDefault', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore', 'DisableSR', 'REG_DWORD', '1'),
  @('HKLM\SYSTEM\CurrentControlSet\Control\Session Manager', 'DisableWpbtExecution', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\Device Metadata', 'PreventDeviceMetadataFromNetwork', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching', 'SearchOrderConfig', 'REG_DWORD', '1'),
  @('HKLM\SYSTEM\CurrentControlSet\Control\FileSystem', 'MaximumTunnelEntries', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient', 'DoHPolicy', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance', 'MaintenanceDisabled', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting', 'Disabled', 'REG_DWORD', '1'),
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting', 'Disabled', 'REG_DWORD', '1'),
  @('HKLM\SYSTEM\CurrentControlSet\Control', 'WaitToKillServiceTimeout', 'REG_SZ', '2000'),
  @('HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management', 'ClearPageFileAtShutdown', 'REG_DWORD', '0'),
  # v46: ottimizzazione gaming statica sempre attiva (niente interruttore e niente pagina dedicata in Orbit)
  @('HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR', 'AllowGameDVR', 'REG_DWORD', '0'),
  @('HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile', 'SystemResponsiveness', 'REG_DWORD', '10'),
  @('HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile', 'NetworkThrottlingIndex', 'REG_DWORD', '0xffffffff')
)
$okPol = 0
foreach ($p in $policies) {
  & reg.exe add $p[0] /v $p[1] /t $p[2] /d $p[3] /f 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) { $okPol++ }
}
$res.policiesCount = $okPol
$res.policiesReapplied = ($okPol -eq $policies.Count)
W "Registry policies re-applied: $okPol/$($policies.Count)"

# 2) Re-apply LGPO policy text (ARSO/background apps, SmartScreen, DeliveryOptimization, etc.)
try {
  $lgpoExe = 'C:\Program Files\CachyWin\tools\LGPO.exe'
  $lgpoTxt = 'C:\Program Files\CachyWin\cachywin_lgpo.txt'
  if ((Test-Path $lgpoExe) -and (Test-Path $lgpoTxt)) {
    $lp = Start-Process -FilePath $lgpoExe -ArgumentList "/t `"$lgpoTxt`"" -Wait -PassThru -WindowStyle Hidden
    $res.lgpoRc = $lp.ExitCode
    W "LGPO re-apply rc=$($lp.ExitCode)"
  }
} catch { $res.notes += ("LGPO ERR: " + $_.Exception.Message) }

# 3) Restore tuned service Start values if an update silently changed them
$starts = [ordered]@{
  CldFlt = 4; storqosflt = 4; Ndu = 4; wcifs = 3; WerSvc = 4; WSearch = 4; DPS = 4; UsoSvc = 3
  Spooler = 2; bthserv = 3; LanmanServer = 3
  edgeupdate = 4; edgeupdatem = 4
}
$checked = @(); $restored = @()
foreach ($name in $starts.Keys) {
  $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$name"
  if (Test-Path $k) {
    $checked += $name
    $cur = (Get-ItemProperty -Path $k -Name Start -EA SilentlyContinue).Start
    if ($null -ne $cur -and [int]$cur -ne [int]$starts[$name]) {
      Set-ItemProperty -Path $k -Name Start -Value ([int]$starts[$name]) -Type DWord -Force -EA SilentlyContinue
      $restored += "$name=$($cur)->$($starts[$name])"
    }
    if ($name -eq 'Spooler') {
      $da = (Get-ItemProperty -Path $k -Name DelayedAutostart -EA SilentlyContinue).DelayedAutostart
      if ($null -eq $da -or [int]$da -ne 1) {
        Set-ItemProperty -Path $k -Name DelayedAutostart -Value 1 -Type DWord -Force -EA SilentlyContinue
      }
    }
  }
}
# v37: memory profile (SysMain Auto, MMAgent compression/combining on + PreLaunch off, on-demand services,
# WlanSvc Auto when Wi-Fi exists). v36 never re-applied MMAgent here, so ApplicationPreLaunch drifted back to True.
# No -StopNow: a running WSL/Hyper-V session is never interrupted, only the start type is restored.
try {
  $memProfile = 'C:\Program Files\CachyWin\CachyWin-MemoryProfile.ps1'
  if (Test-Path $memProfile) {
    $mp = & $memProfile
    foreach ($c in @($mp.servicesChanged)) { if ($c) { $restored += $c } }
    $res.memoryProfile = [ordered]@{ sysMain = $mp.sysMain; memoryCompression = $mp.memoryCompression; pageCombining = $mp.pageCombining; preLaunch = $mp.preLaunch; launchPrefetch = $mp.launchPrefetch; wlan = $mp.wlan }
    if ($mp.preLaunch -or -not $mp.memoryCompression) { $res.status = 'warn'; $res.notes += 'MMAgent non conforme dopo re-apply' }
    W ("MemoryProfile: SysMain={0} Comp={1} Comb={2} PreLaunch={3} changed={4}" -f $mp.sysMain, $mp.memoryCompression, $mp.pageCombining, $mp.preLaunch, ($mp.servicesChanged -join ','))
  } else { $res.notes += 'CachyWin-MemoryProfile.ps1 assente' }
} catch { $res.notes += ("MemoryProfile ERR: " + $_.Exception.Message) }
# v46: Reserved Storage stays off and redundant native UIs stay hidden after a cumulative update (cheap, no scans)
try {
  $slim = 'C:\Program Files\CachyWin\CachyWin-SystemSlim.ps1'
  if (Test-Path $slim) {
    $sl = & $slim -UiOnly
    $res.systemSlim = "reserved=$($sl.reservedStorage) uiHidden=$(@($sl.uiHiddenNow).Count)"
    W "SystemSlim: $($res.systemSlim)"
  } else { $res.systemSlim = 'missing' }
} catch { $res.systemSlim = 'error'; $res.notes += ("SystemSlim ERR: " + $_.Exception.Message) }
# v43: dopo un driver video arrivato da Windows Update il ripiego Vulkan software va rivalutato
try {
  $gs = 'C:\Program Files\CachyWin\CachyWin-GpuVulkan.ps1'
  if (Test-Path $gs) { $res.gpu = "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gs -Setup | Select-Object -Last 1)"; W "GPU: $($res.gpu)" }
} catch { $res.notes += "GPU ERR: $($_.Exception.Message)" }
$res.servicesChecked = $checked
$res.servicesRestored = $restored
W ("Services checked={0} restored={1} {2}" -f $checked.Count, $restored.Count, ($restored -join ', '))
# v36 final: keep EdgeUpdate disabled — drop any recreated task and the self-updating client folder
try {
  if (Test-Path 'C:\Program Files (x86)\Microsoft\EdgeUpdate') {
    Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'MicrosoftEdgeUpdate*' -or (($_.Actions | ForEach-Object { $_.Execute }) -match 'Microsoft\\EdgeUpdate') } | ForEach-Object {
      Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false -ErrorAction SilentlyContinue
    }
    Stop-Process -Name MicrosoftEdgeUpdate,CopilotUpdate -Force -ErrorAction SilentlyContinue
    foreach ($euSvc in @('edgeupdate','edgeupdatem')) { & sc.exe stop $euSvc 2>&1 | Out-Null; & sc.exe config $euSvc start= disabled 2>&1 | Out-Null }
    Remove-Item 'C:\Program Files (x86)\Microsoft\EdgeUpdate' -Recurse -Force -ErrorAction SilentlyContinue
    W 'EdgeUpdate client removed'
  }
} catch { $res.notes += ("EdgeUpdate cleanup ERR: " + $_.Exception.Message) }

# 3b) v49: "Microsoft Print to PDF" quando Windows non riesce a installarla (evento 359, errore 587; docs/PRINT_TO_PDF.md)
try {
  $pp = 'C:\Program Files\CachyWin\CachyWin-PrintToPdf.ps1'
  if (Test-Path $pp) {
    $res.printToPdf = "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $pp -Setup | Select-Object -Last 1)"; W "PrintToPdf: $($res.printToPdf)"
    if ($res.printToPdf -like 'error*') { $res.status = 'warn' }
  }
} catch { $res.notes += "PrintToPdf ERR: $($_.Exception.Message)" }

# 4) Re-lock protected ETW AutoLoggers (NetCore / ReadyBoot / SpoolerLogger)
try {
  $lock = 'C:\Program Files\CachyWin\Lock-AutoLogger.ps1'
  if (Test-Path $lock) {
    & $lock -Names @('NetCore', 'ReadyBoot', 'SpoolerLogger') 2>&1 | Out-Null
    $res.autologgersRelocked = $true
    W 'AutoLoggers re-locked (NetCore/ReadyBoot/SpoolerLogger)'
  }
} catch { $res.notes += ("AutoLogger ERR: " + $_.Exception.Message) }

# 5) v41: weekly update check task
try {
  $ctl = 'C:\Program Files\CachyWin\orbit.exe'
  if ((Test-Path $ctl) -and -not (Get-ScheduledTask -TaskName 'CachyWin-UpdateCheck' -EA SilentlyContinue)) {
    $ut = Start-Process $ctl -ArgumentList '--install-update-task' -PassThru -WindowStyle Hidden
    $null = $ut.WaitForExit(120000)
    $res.updateTaskRestored = [bool](Get-ScheduledTask -TaskName 'CachyWin-UpdateCheck' -EA SilentlyContinue)
    W "CachyWin-UpdateCheck missing: restored=$($res.updateTaskRestored)"
  }
} catch { $res.notes += ("UpdateCheck ERR: " + $_.Exception.Message) }

# 6) v41: images up to v40 set BBR2, which stalls localhost traffic on 24H2 (see Tune-NetworkHardware.ps1)
try {
  if ((& netsh.exe int tcp show supplemental internet | Out-String) -match 'bbr2') {
    & netsh.exe int tcp set supplemental template=internet congestionprovider=cubic 2>&1 | Out-Null
    $res.tcpProviderFixed = ($LASTEXITCODE -eq 0)
    W "TCP congestion provider BBR2 -> CUBIC rc=$LASTEXITCODE"
  }
} catch { $res.notes += ("TCP provider ERR: " + $_.Exception.Message) }

# 7) v49: Helium ufficiale si aggiorna da solo e rimette il suo collegamento Start: di nuovo tutto su cachywin-helium.exe (docs/BROWSER.md)
try {
  $hs = 'C:\Program Files\CachyWin\CachyWin-Helium.ps1'
  if (Test-Path $hs) { $res.helium = "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $hs -Setup | Select-Object -Last 1)"; W "Helium: $($res.helium)" }
} catch { $res.notes += "Helium ERR: $($_.Exception.Message)" }

$end = Get-Date
$res.finishedAt = $end.ToString('o')
$res.durationSec = [math]::Round(($end - $start).TotalSeconds, 1)
try { $res | ConvertTo-Json -Depth 4 | Set-Content -Path $stateFile -Encoding UTF8 -Force } catch { W "State write ERR: $($_.Exception.Message)" }
W ("=== CachyWin-SelfHeal COMPLETE status={0} restored={1} policies={2}/{3} ===" -f $res.status, $restored.Count, $okPol, $policies.Count)
exit 0
