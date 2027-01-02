# CachyWin v36 - Weekly Zero-Touch Maintenance & Drift Audit (runs as SYSTEM)
# Writes C:\ProgramData\CachyWin\maintenance-last.json (read by Orbit GPUI/CLI)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
$logDir = 'C:\Windows\Logs'
$log = Join-Path $logDir 'CachyWin-Maintenance.log'
$stateFile = Join-Path $root 'maintenance-last.json'
$histFile = Join-Path $root 'maintenance-history.log'
$goldenFile = Join-Path $root 'golden-state.json'
New-Item -ItemType Directory -Force -Path $root, $logDir | Out-Null
function W([string]$m) {
  $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
  Add-Content -Path $log -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
  Write-Host $line
}
function FreeMB { try { return [math]::Round((Get-PSDrive -Name C).Free / 1MB, 1) } catch { return 0 } }

$start = Get-Date
$res = [ordered]@{
  version = '1.0'; task = 'CachyWin-Maintenance'; startedAt = $start.ToString('o'); finishedAt = $null
  status = 'running'; durationSec = 0
  freeBeforeMB = 0; freeAfterMB = 0; reclaimedMB = 0
  dismCleanup = 'skipped'; cleanupDownload = 'skipped'; cleanupTemp = 'skipped'; cleanupCbsLogs = 'skipped'
  trim = 'skipped'; logCaps = 'skipped'; lgpoReapply = 'skipped'; memoryProfile = 'skipped'; fileAssoc = 'skipped'; appConfig = 'skipped'; winRust = 'skipped'; diskCompact = 'skipped'; backupStatus = 'skipped'; systemSlim = 'skipped'
  driftAuditOk = $false; driftNewServices = @(); driftNewTasks = @(); driftNewDrivers = @(); driftNewFilters = @()
  notes = @()
}
$res.freeBeforeMB = FreeMB
W "=== CachyWin-Maintenance START (free=$($res.freeBeforeMB) MB) ==="

# 1) WinSxS component cleanup (superseded components, keeps servicing intact)
try {
  $p = Start-Process -FilePath 'dism.exe' -ArgumentList '/Online /Cleanup-Image /StartComponentCleanup /Quiet' -PassThru -WindowStyle Hidden
  if ($p.WaitForExit(1800000)) { $res.dismCleanup = "rc=$($p.ExitCode)"; W "DISM StartComponentCleanup rc=$($p.ExitCode)" }
  else { try { $p.Kill() } catch {}; $res.dismCleanup = 'timeout'; W 'DISM StartComponentCleanup TIMEOUT' }
} catch { $res.dismCleanup = 'error'; W "DISM ERR: $($_.Exception.Message)" }

# 2) Windows Update download cache
try {
  $dl = Join-Path $env:WINDIR 'SoftwareDistribution\Download'
  if (Test-Path $dl) {
    $before = (Get-ChildItem $dl -Recurse -Force -EA SilentlyContinue | Measure-Object Length -Sum).Sum
    Get-ChildItem $dl -Force -EA SilentlyContinue | Remove-Item -Recurse -Force -EA SilentlyContinue
    $res.cleanupDownload = "ok ($([math]::Round(($before/1MB),1)) MB)"; W "Cleaned SoftwareDistribution\Download ($([math]::Round(($before/1MB),1)) MB)"
  }
} catch { $res.cleanupDownload = 'error'; W "SoftwareDistribution ERR: $($_.Exception.Message)" }

# 3) Temporary folders
try {
  foreach ($t in @((Join-Path $env:WINDIR 'Temp'), $env:TEMP)) {
    if ($t -and (Test-Path $t)) { Get-ChildItem $t -Force -EA SilentlyContinue | Remove-Item -Recurse -Force -EA SilentlyContinue }
  }
  $res.cleanupTemp = 'ok'; W 'Cleaned Windows\Temp and SYSTEM temp'
} catch { $res.cleanupTemp = 'error'; W "Temp ERR: $($_.Exception.Message)" }

# 4) Old CBS log archives (keep current CBS.log; only .cab older than 14 days)
try {
  $cbs = Join-Path $env:WINDIR 'Logs\CBS'
  $n = 0
  if (Test-Path $cbs) {
    Get-ChildItem $cbs -Filter '*.cab' -Force -EA SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-14) } | ForEach-Object { Remove-Item $_.FullName -Force -EA SilentlyContinue; $n++ }
  }
  $res.cleanupCbsLogs = "removed=$n"; W "Removed $n old CBS archives"
} catch { $res.cleanupCbsLogs = 'error'; W "CBS logs ERR: $($_.Exception.Message)" }

# 5) TRIM on C:
try {
  $tOut = & Optimize-Volume -DriveLetter C -ReTrim -Verbose 4>&1 2>&1 | Out-String
  $res.trim = 'ok'; W ("TRIM C: ok :: " + (($tOut -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)))
} catch { $res.trim = 'error'; W "TRIM ERR: $($_.Exception.Message)" }

# 6) Cap event logs (System / Application 8 MB each)
try {
  & wevtutil.exe sl System /ms:8388608 2>$null | Out-Null
  & wevtutil.exe sl Application /ms:8388608 2>$null | Out-Null
  $res.logCaps = 'ok'; W 'Event log caps set: System/Application = 8 MB'
} catch { $res.logCaps = 'error' }

# 7) Re-apply persistent LGPO policies (self-healing against update drift)
try {
  $lgpoExe = 'C:\Program Files\CachyWin\tools\LGPO.exe'
  $lgpoTxt = 'C:\Program Files\CachyWin\cachywin_lgpo.txt'
  if ((Test-Path $lgpoExe) -and (Test-Path $lgpoTxt)) {
    $lp = Start-Process -FilePath $lgpoExe -ArgumentList "/t `"$lgpoTxt`"" -Wait -PassThru -WindowStyle Hidden
    $res.lgpoReapply = "rc=$($lp.ExitCode)"; W "LGPO re-apply rc=$($lp.ExitCode)"
  } else { $res.lgpoReapply = 'missing'; W 'LGPO.exe or cachywin_lgpo.txt missing' }
} catch { $res.lgpoReapply = 'error'; W "LGPO ERR: $($_.Exception.Message)" }

# 7b) v37: re-apply memory profile (SysMain Auto, MMAgent, on-demand services) - weekly drift guard
try {
  $memProfile = 'C:\Program Files\CachyWin\CachyWin-MemoryProfile.ps1'
  if (Test-Path $memProfile) {
    $mp = & $memProfile
    $res.memoryProfile = "SysMain=$($mp.sysMain) Comp=$($mp.memoryCompression) Comb=$($mp.pageCombining) PreLaunch=$($mp.preLaunch) changed=$(@($mp.servicesChanged).Count)"
    W "MemoryProfile re-apply: $($res.memoryProfile)"
  } else { $res.memoryProfile = 'missing' }
} catch { $res.memoryProfile = 'error'; W "MemoryProfile ERR: $($_.Exception.Message)" }

# 7c) v38: re-assert lightweight default apps / machine-wide associations (WU or app installers may reset them)
try {
  $faScript = 'C:\Program Files\CachyWin\CachyWin-FileAssoc.ps1'
  if (Test-Path $faScript) {
    $fa = & $faScript
    $res.fileAssoc = "text=$($fa.text) image=$($fa.image) media=$($fa.media) assoc=$($fa.associations)"
    W "FileAssoc re-apply: $($res.fileAssoc)"
  } else { $res.fileAssoc = 'missing' }
} catch { $res.fileAssoc = 'error'; W "FileAssoc ERR: $($_.Exception.Message)" }

# 7d) v39: re-assert Helium memory-saver policies, GlazeWM autostart, missing app configs (user edits are kept)
try {
  $acScript = 'C:\Program Files\CachyWin\CachyWin-AppConfig.ps1'
  if (Test-Path $acScript) {
    $ac = & $acScript
    $res.appConfig = "heliumPolicy=$($ac.heliumPolicy) glazewm=$($ac.glazewm) autostart=$($ac.glazewmAutostart) written=$($ac.filesWritten)"
    W "AppConfig re-apply: $($res.appConfig)"
  } else { $res.appConfig = 'missing' }
} catch { $res.appConfig = 'error'; W "AppConfig ERR: $($_.Exception.Message)" }

# 7d2) v43: Vulkan - fallback software solo se la scheda non ha Vulkan (un driver nuovo lo rende inutile)
try {
  $gs = 'C:\Program Files\CachyWin\CachyWin-GpuVulkan.ps1'
  $res.gpu = if (Test-Path $gs) { "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gs -Setup | Select-Object -Last 1)" } else { 'missing' }
  W "GPU: $($res.gpu)"
} catch { $res.gpu = 'error'; W "GPU ERR: $($_.Exception.Message)" }

# 7d3) v49: "Microsoft Print to PDF" quando Windows non riesce a installarla (evento 359, errore 587; docs/PRINT_TO_PDF.md)
try {
  $pp = 'C:\Program Files\CachyWin\CachyWin-PrintToPdf.ps1'
  $res.printToPdf = if (Test-Path $pp) { "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $pp -Setup | Select-Object -Last 1)" } else { 'missing' }
  W "PrintToPdf: $($res.printToPdf)"
} catch { $res.printToPdf = 'error'; W "PrintToPdf ERR: $($_.Exception.Message)" }

# 7e) v40: WinRust stays on the tested version (its hourly network updater off), components present
try {
  $wrScript = 'C:\Program Files\CachyWin\CachyWin-WinRust.ps1'
  if (Test-Path $wrScript) {
    $wr = & $wrScript
    $res.winRust = "components=$(@($wr.components).Count)/8 autoUpdateOff=$($wr.autoUpdateOff)"
    W "WinRust check: $($res.winRust)"
  } else { $res.winRust = 'missing' }
} catch { $res.winRust = 'error'; W "WinRust ERR: $($_.Exception.Message)" }

# 7f) v40: compress what application updates rewrote since last week (already compressed files are skipped)
try {
  $dcScript = 'C:\Program Files\CachyWin\CachyWin-DiskCompact.ps1'
  if (Test-Path $dcScript) {
    $dc = & $dcScript -MaxSeconds 600
    $res.diskCompact = "gained=$($dc.gainedMB)MB folders=$($dc.done)/$($dc.folders) sec=$($dc.durationSec)"
    W "DiskCompact: $($res.diskCompact)"
  } else { $res.diskCompact = 'missing' }
} catch { $res.diskCompact = 'error'; W "DiskCompact ERR: $($_.Exception.Message)" }

# 7f2) v46: Reserved Storage off, redundant native UIs hidden, DriverStore old duplicates removed,
#      dead LCU/log/WER/dump files cleaned, periodic WinSxS ResetBase (~75 days)
try {
  $slScript = 'C:\Program Files\CachyWin\CachyWin-SystemSlim.ps1'
  if (Test-Path $slScript) {
    $sl = & $slScript
    $res.systemSlim = "reserved=$($sl.reservedStorage) uiHidden=$(@($sl.uiHiddenNow).Count) driverStore=$($sl.driverStore) lcu=$($sl.lcuCacheMB)MB logs=$($sl.logsMB)MB freed=$($sl.freedMB)MB resetBase=$($sl.resetBase)"
    W "SystemSlim: $($res.systemSlim)"
  } else { $res.systemSlim = 'missing' }
} catch { $res.systemSlim = 'error'; W "SystemSlim ERR: $($_.Exception.Message)" }

# 7g) v41: refresh backup status (free space at the destination, last image/file backup) for the Dashboard
try {
  $bkScript = 'C:\Program Files\CachyWin\CachyWin-Backup.ps1'
  if (Test-Path $bkScript) {
    $bk = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bkScript -Status | Out-String) | ConvertFrom-Json
    $res.backupStatus = "image=$($bk.image.configured)/$($bk.image.lastStatus) files=$($bk.files.configured)/$($bk.files.lastStatus)"
    W "Backup: $($res.backupStatus)"
  } else { $res.backupStatus = 'missing' }
} catch { $res.backupStatus = 'error'; W "Backup status ERR: $($_.Exception.Message)" }

# 8) Drift audit vs golden snapshot captured by V36-PostBootFinalize
try {
  if (Test-Path $goldenFile) {
    $g = Get-Content -Path $goldenFile -Raw -EA Stop | ConvertFrom-Json
    $gSvc = @($g.runningServices)
    $gTask = @($g.nonMicrosoftTasks)
    $gDrv = @($g.kernelDrivers)
    $gFilt = @($g.minifilters)

    # Only auto-start services (exclude per-user _xxxx instances and on-demand/trigger-started services like defragsvc/fhsvc/WPDBusEnum)
    $curSvc = @(Get-CimInstance Win32_Service -EA SilentlyContinue | Where-Object { $_.State -eq 'Running' -and $_.StartMode -eq 'Auto' } | ForEach-Object { $_.Name })
    $newSvc = @($curSvc | Where-Object { ($gSvc -notcontains $_) -and ($_ -notmatch '_[0-9a-f]{4,}$') } | Sort-Object -Unique)
    $curTask = @(Get-ScheduledTask -EA SilentlyContinue | Where-Object { $_.TaskPath -notlike '\Microsoft\*' -and $_.TaskName -notlike 'CachyWin-*' } | ForEach-Object { ($_.TaskPath + $_.TaskName) })
    $newTask = @($curTask | Where-Object { $gTask -notcontains $_ } | Sort-Object -Unique)
    $curDrv = @(& driverquery.exe /fo csv /nh 2>$null | ForEach-Object { ($_ -split ',')[0].Trim('"') } | Where-Object { $_ })
    $newDrv = @($curDrv | Where-Object { $gDrv -notcontains $_ } | Sort-Object -Unique)
    $curFilt = @(& fltmc.exe filters 2>$null | Select-Object -Skip 1 | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ -and $_ -notmatch '^(Filter|Legacy|Frame|---)' })
    $newFilt = @($curFilt | Where-Object { $gFilt -notcontains $_ } | Sort-Object -Unique)

    $res.driftNewServices = @($newSvc | Select-Object -First 40)
    $res.driftNewTasks = @($newTask | Select-Object -First 40)
    $res.driftNewDrivers = @($newDrv | Select-Object -First 40)
    $res.driftNewFilters = @($newFilt | Select-Object -First 40)
    $res.driftAuditOk = $true
    W ("Drift audit: +{0} services, +{1} tasks, +{2} drivers, +{3} filters" -f $newSvc.Count, $newTask.Count, $newDrv.Count, $newFilt.Count)
    if ($newSvc.Count) { W ("  new services: " + ($newSvc -join ', ')) }
    if ($newTask.Count) { W ("  new tasks: " + ($newTask -join ', ')) }
    if ($newDrv.Count) { W ("  new drivers: " + ($newDrv -join ', ')) }
    if ($newFilt.Count) { W ("  new filters: " + ($newFilt -join ', ')) }
  } else { $res.notes += 'golden-state.json assente'; W 'golden-state.json missing' }
} catch { $res.notes += ("drift ERR: " + $_.Exception.Message); W "Drift audit ERR: $($_.Exception.Message)" }

# 9) Finalize result
$end = Get-Date
$res.finishedAt = $end.ToString('o')
$res.durationSec = [math]::Round(($end - $start).TotalSeconds, 1)
$res.freeAfterMB = FreeMB
$res.reclaimedMB = [math]::Round($res.freeAfterMB - $res.freeBeforeMB, 1)
$res.status = 'ok'
try {
  $res | ConvertTo-Json -Depth 5 | Set-Content -Path $stateFile -Encoding UTF8 -Force
  $hist = "{0}`tstatus={1}`tduration={2}s`treclaimed={3}MB`tdrift=+{4}svc/+{5}task/+{6}drv/+{7}flt`tlgpo={8}`tdism={9}" -f $res.finishedAt, $res.status, $res.durationSec, $res.reclaimedMB, $res.driftNewServices.Count, $res.driftNewTasks.Count, $res.driftNewDrivers.Count, $res.driftNewFilters.Count, $res.lgpoReapply, $res.dismCleanup
  Add-Content -Path $histFile -Value $hist -Encoding UTF8 -ErrorAction SilentlyContinue
} catch { W "State write ERR: $($_.Exception.Message)" }
W ("=== CachyWin-Maintenance COMPLETE status={0} duration={1}s reclaimed={2}MB ===" -f $res.status, $res.durationSec, $res.reclaimedMB)
exit 0
