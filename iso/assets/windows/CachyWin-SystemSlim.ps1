# CachyWin v46 - Disk & UI slimming (safe, idempotent, re-applied by SelfHeal/Maintenance)
#  - Reserved Storage off: DISM /Online /Set-ReservedStorageState /State:Disabled (frees ~7 GB on C:, 0 MB RAM)
#  - Redundant native UIs hidden (renamed *.disabled in System32): resmon, perfmon, taskschd.msc, firewall.cpl, WF.msc, cleanmgr
#    (Orbit + Argus replace them; the files are only renamed, so <name>.disabled -> <name> restores one)
#  - DriverStore: removes superseded third-party driver packages (same INF and same hardware IDs, older version), never /force and never
#    a package still bound to a device (pnputil refuses and the package stays)
#  - WinSxS/LCU/log cleanup: SoftwareDistribution\Download, old CBS/DISM/WindowsUpdate/MoSetup/Panther logs, WER, dumps,
#    DeliveryOptimization cache, old Windows\Temp entries; periodic DISM /StartComponentCleanup /ResetBase (~75 days)
# Modes: -FirstBoot (finalize: Reserved Storage + UI + deep cleanup, ResetBase is done by the finalizer itself)
#        -UiOnly    (SelfHeal after Windows Update: Reserved Storage + UI only, cheap)
#        default    (weekly Maintenance: everything)
# -DryRun: report only, changes nothing.
param([switch]$FirstBoot, [switch]$UiOnly, [switch]$DryRun, [int]$MaxSeconds = 240)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
$stateFile = Join-Path $root 'system-slim-last.json'
$start = Get-Date
$mode = if ($FirstBoot) { 'firstboot' } elseif ($UiOnly) { 'uionly' } else { 'maintenance' }
$res = [ordered]@{
  version = '47.0'; at = $start.ToString('o'); mode = $mode; dryRun = [bool]$DryRun
  reservedStorage = 'skipped'; uiHiddenNow = @(); uiAlreadyHidden = @()
  driverStore = 'skipped'; driverStoreNotes = @()
  lcuCacheMB = 0; logsMB = 0; freedMB = 0; resetBase = 'skipped'; lastResetBase = $null
  durationSec = 0; notes = @()
}
function Get-DirMB([string]$path) {
  if (-not (Test-Path -LiteralPath $path)) { return 0 }
  $sum = (Get-ChildItem -LiteralPath $path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
  if ($null -eq $sum) { return 0 }
  [math]::Round($sum / 1MB, 1)
}
# Hardware IDs of an INF, each with its OS decoration (PCI\VEN_..@ntamd64.10.0), as one comparable string.
# $null when anything is unclear (unreadable file, line continuation, string token inside an ID, no ID): the caller then keeps the package.
function Get-InfIds([string]$path) {
  try {
    $sec = @{}; $cur = ''
    foreach ($raw in [IO.File]::ReadAllLines($path)) {
      $l = ($raw -replace ';.*$', '').Trim()
      if ($l -match '^\[(.+)\]$') { $cur = $Matches[1].Trim().ToLowerInvariant(); if (-not $sec.ContainsKey($cur)) { $sec[$cur] = New-Object Collections.Generic.List[string] } }
      elseif ($l -and $cur) { $sec[$cur].Add($l) }
    }
    if (-not $sec.ContainsKey('manufacturer')) { return $null }
    $ids = New-Object Collections.Generic.SortedSet[string]
    foreach ($m in $sec['manufacturer']) {
      $eq = $m.IndexOf('='); if ($eq -lt 0 -or $m.EndsWith('\')) { return $null }
      $f = @($m.Substring($eq + 1).Split(',') | ForEach-Object { $_.Trim().Trim('"').ToLowerInvariant() })
      foreach ($deco in @('') + @($f | Select-Object -Skip 1 | Where-Object { $_ })) {
        $name = if ($deco) { "$($f[0]).$deco" } else { $f[0] }
        if (-not $sec.ContainsKey($name)) { continue }
        foreach ($line in $sec[$name]) {
          $eq = $line.LastIndexOf('='); if ($eq -lt 0 -or $line.EndsWith('\')) { return $null }
          $h = @($line.Substring($eq + 1).Split(',') | Select-Object -Skip 1 | ForEach-Object { $_.Trim().Trim('"').ToUpperInvariant() } | Where-Object { $_ })
          if ($h.Count -eq 0 -or ($h -match '%')) { return $null }
          foreach ($x in $h) { $null = $ids.Add("$x@$deco") }
        }
      }
    }
    if ($ids.Count -eq 0) { return $null }
    return ($ids -join '|')
  } catch { return $null }
}
function ConvertTo-Ver([string]$v) { try { return [version]$v } catch { return [version]'0.0.0.0' } }
$prev = $null
try { if (Test-Path -LiteralPath $stateFile) { $prev = Get-Content -LiteralPath $stateFile -Raw -ErrorAction Stop | ConvertFrom-Json } } catch {}
$lastReset = $null
if ($prev -and $prev.lastResetBase) { try { $lastReset = [datetime]::Parse([string]$prev.lastResetBase) } catch {} }
$free0 = (Get-PSDrive C -ErrorAction SilentlyContinue).Free

# ---------------------------------------------------------------------------
# 1) Reserved Storage off (~7 GB on C:, zero RAM). Pending servicing can make DISM refuse:
#    the weekly maintenance retries, so a failure is noted and never fatal.
# ---------------------------------------------------------------------------
if ($DryRun) {
  $rsOut = (& dism.exe /Online /Get-ReservedStorageState 2>&1 | Out-String)
  $rsLine = @($rsOut -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)
  $res.reservedStorage = "dryrun: $($rsLine -join ' ')".Trim()
} else {
  try {
    $rp = Start-Process -FilePath 'dism.exe' -ArgumentList '/Online /Set-ReservedStorageState /State:Disabled /Quiet' -PassThru -WindowStyle Hidden
    if ($rp -and $rp.WaitForExit(180000)) {
      $res.reservedStorage = "rc=$($rp.ExitCode)"
      if ($rp.ExitCode -ne 0) { $res.notes += "ReservedStorage DISM rc=$($rp.ExitCode) (retry in maintenance)" }
    } else {
      if ($rp) { try { $rp.Kill() } catch {} }
      $res.reservedStorage = 'timeout'
    }
  } catch { $res.reservedStorage = 'error'; $res.notes += "ReservedStorage ERR: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------------------
# 2) Redundant native UIs: rename to *.disabled in System32. Windows Update/CBS may restore the
#    original file: SelfHeal/Maintenance run this again and re-hide it. SysWOW64 firewall.cpl too.
# ---------------------------------------------------------------------------
$uiNames = @('resmon.exe', 'perfmon.exe', 'perfmon.msc', 'taskschd.msc', 'wf.msc', 'firewall.cpl', 'cleanmgr.exe')
$uiNow = @(); $uiPrev = @()
foreach ($rel in @('System32', 'SysWOW64')) {
  foreach ($n in $uiNames) {
    if ($rel -eq 'SysWOW64' -and $n -ne 'firewall.cpl') { continue }
    $p = Join-Path $env:WINDIR "$rel\$n"
    $dis = "$p.disabled"
    if (Test-Path -LiteralPath $p) {
      if ($DryRun) { $uiNow += "$rel\$n"; continue }
      & takeown.exe /f $p /a 2>&1 | Out-Null
      & icacls.exe $p /grant 'Administrators:F' 'SYSTEM:F' 2>&1 | Out-Null
      Remove-Item -LiteralPath $dis -Force -ErrorAction SilentlyContinue
      Rename-Item -LiteralPath $p -NewName "$n.disabled" -Force -ErrorAction SilentlyContinue
      if (Test-Path -LiteralPath $p) { $res.notes += "UI still present: $rel\$n" } else { $uiNow += "$rel\$n" }
    } elseif (Test-Path -LiteralPath $dis) { $uiPrev += "$rel\$n" }
  }
}
$res.uiHiddenNow = $uiNow
$res.uiAlreadyHidden = $uiPrev

# ---------------------------------------------------------------------------
# 3) DriverStore: older duplicates of the same driver (OriginalFileName + Provider + Class + identical hardware IDs).
#    v47: different chips can share an INF name (qcwlan64.inf: WCN685x and WCN785x), so the name alone is not enough.
#    When the hardware IDs cannot be read the package is kept.
#    Only packages strictly older than the newest one of their group are candidates; pnputil
#    without /force deletes a package only if no device is bound to it. Weekly maintenance only.
# ---------------------------------------------------------------------------
if (-not $UiOnly) {
  $dsDir = Join-Path $env:WINDIR 'System32\DriverStore\FileRepository'
  $dsBefore = Get-DirMB $dsDir
  $dsRemoved = 0; $dsCandidates = 0; $dsKept = 0; $dsUnread = 0; $dsNotes = @()
  try {
    $drv = @(Get-WindowsDriver -Online -ErrorAction Stop)
    $byName = @($drv | Where-Object { $_.Driver -match '^oem\d+\.inf$' -and $_.OriginalFileName } | Group-Object {
      $leaf = Split-Path -Leaf ([string]$_.OriginalFileName)
      ("{0}|{1}|{2}" -f $leaf, $_.ProviderName, $_.ClassName).ToLowerInvariant()
    } | Where-Object { $_.Count -gt 1 })
    $groups = @(foreach ($n in $byName) {
      $n.Group | ForEach-Object {
        $ids = Get-InfIds ([string]$_.OriginalFileName)
        if ($ids) { [pscustomobject]@{ ids = $ids; drv = $_ } }
        else { $dsUnread++; $dsNotes += "kept $($_.Driver) $(Split-Path -Leaf ([string]$_.OriginalFileName)) $($_.Version) (hardware IDs not readable)" }
      } | Group-Object ids
    })
    foreach ($g in $groups) {
      if ($g.Count -lt 2) { continue }
      $sorted = @($g.Group.drv | Sort-Object @{ Expression = { ConvertTo-Ver ([string]$_.Version) }; Descending = $true },
                                          @{ Expression = { [string]$_.Date }; Descending = $true })
      $keep = $sorted[0]
      foreach ($old in @($sorted | Select-Object -Skip 1)) {
        $dsCandidates++
        if ($DryRun) { $dsNotes += "would-remove $($old.Driver) $(Split-Path -Leaf ([string]$old.OriginalFileName)) $($old.Version) (kept $($keep.Driver) $($keep.Version))"; continue }
        $null = & pnputil.exe /delete-driver $old.Driver 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0) {
          $dsRemoved++
          $dsNotes += "removed $($old.Driver) $(Split-Path -Leaf ([string]$old.OriginalFileName)) $($old.Version) (kept $($keep.Driver) $($keep.Version))"
        } else {
          $dsKept++
          $dsNotes += "kept $($old.Driver) (in use) $(Split-Path -Leaf ([string]$old.OriginalFileName)) $($old.Version)"
        }
      }
    }
    $dsAfter = Get-DirMB $dsDir
    $dsFreed = [math]::Round([math]::Max(0, $dsBefore - $dsAfter), 1)
    $res.driverStore = "removed=$dsRemoved candidates=$dsCandidates keptInUse=$dsKept unreadable=$dsUnread freed=$($dsFreed)MB"
  } catch {
    $res.driverStore = 'error'
    $dsNotes += "ERR: $($_.Exception.Message)"
  }
  $res.driverStoreNotes = @($dsNotes | Select-Object -First 25)
}

# ---------------------------------------------------------------------------
# 4) LCU/WinSxS cache + logs + dumps (idempotent; only clearly dead/old files)
# ---------------------------------------------------------------------------
if (-not $UiOnly) {
  $freedBytes = 0L
  function Remove-OldLogs([string]$dir, [string]$filter, [int]$days) {
    if ($DryRun -or -not (Test-Path -LiteralPath $dir)) { return }
    $cut = (Get-Date).AddDays(-$days)
    Get-ChildItem -LiteralPath $dir -Filter $filter -File -Force -ErrorAction SilentlyContinue |
      Where-Object { $_.LastWriteTime -lt $cut } |
      ForEach-Object { $script:freedBytes += $_.Length; Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
  }
  function Clear-Dead([string]$dir, [switch]$OlderThanTwoDays) {
    if (-not (Test-Path -LiteralPath $dir)) { return }
    $cut = (Get-Date).AddDays(-2)
    Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue | Where-Object {
      (-not $OlderThanTwoDays) -or ($_.LastWriteTime -lt $cut)
    } | ForEach-Object {
      $len = 0L
      try { if ($_.PSIsContainer) { $len = [int64]((Get-ChildItem -LiteralPath $_.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum) } else { $len = [int64]$_.Length } } catch {}
      Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
      if (-not (Test-Path -LiteralPath $_.FullName)) { $script:freedBytes += $len }
    }
  }
  # LCU / WU download cache
  $dl = Join-Path $env:WINDIR 'SoftwareDistribution\Download'
  $dlBefore = Get-DirMB $dl
  if (-not $DryRun) { Clear-Dead $dl }
  $dlAfter = Get-DirMB $dl
  $res.lcuCacheMB = [math]::Round([math]::Max(0, $dlBefore - $dlAfter), 1)

  $logsStart = $freedBytes
  $win = $env:WINDIR
  Remove-OldLogs (Join-Path $win 'Logs\CBS') '*.cab' 2            # superseded CBS archives; CBS.log is kept
  Remove-OldLogs (Join-Path $win 'Logs\CBS') '*.persist' 30
  Remove-OldLogs (Join-Path $win 'Logs\DISM') '*.log' 7
  Remove-OldLogs (Join-Path $win 'Logs\MoSetup') '*.log' 7
  Remove-OldLogs (Join-Path $win 'Logs\WindowsUpdate') '*.etl' 7
  Remove-OldLogs (Join-Path $win 'Panther') '*.log' 7
  Remove-OldLogs (Join-Path $win 'Temp') '*.log' 7
  if (-not $DryRun) {
    Clear-Dead (Join-Path $win 'LiveKernelReports')
    Clear-Dead (Join-Path $win 'Minidump')
    foreach ($w in @('ReportArchive', 'ReportQueue', 'Temp')) { Clear-Dead (Join-Path $env:ProgramData "Microsoft\Windows\WER\$w") }
    Clear-Dead (Join-Path $win 'ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache')
    Clear-Dead (Join-Path $win 'Temp') -OlderThanTwoDays
  }
  $res.logsMB = [math]::Round(($freedBytes - $logsStart) / 1MB, 1)
}

# ---------------------------------------------------------------------------
# 5) Periodic WinSxS ResetBase in maintenance (~75 days; finalize already does it at install)
# ---------------------------------------------------------------------------
if ($FirstBoot) {
  $res.resetBase = 'done-by-finalize'
  $lastReset = Get-Date
} elseif (-not $UiOnly) {
  if (-not $lastReset -or ((Get-Date) - $lastReset).TotalDays -ge 75) {
    if ($DryRun) { $res.resetBase = 'due' }
    else {
      try {
        $rp2 = Start-Process -FilePath 'dism.exe' -ArgumentList '/Online /Cleanup-Image /StartComponentCleanup /ResetBase /Quiet' -PassThru -WindowStyle Hidden
        if ($rp2 -and $rp2.WaitForExit(900000)) {
          $res.resetBase = "rc=$($rp2.ExitCode)"
          if ($rp2.ExitCode -eq 0) { $lastReset = Get-Date }
        } else {
          if ($rp2) { try { $rp2.Kill() } catch {} }
          $res.resetBase = 'timeout'
        }
      } catch { $res.resetBase = 'error'; $res.notes += "ResetBase ERR: $($_.Exception.Message)" }
    }
  } else { $res.resetBase = "skipped ($([int]((Get-Date) - $lastReset).TotalDays)d since last)" }
}
if ($lastReset) { $res.lastResetBase = $lastReset.ToString('o') }

$end = Get-Date
$res.durationSec = [int][math]::Round(($end - $start).TotalSeconds)
$free1 = (Get-PSDrive C -ErrorAction SilentlyContinue).Free
if ($null -ne $free0 -and $null -ne $free1) { $res.freedMB = [math]::Round(($free1 - $free0) / 1MB, 1) }
if (-not $DryRun) {
  try {
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $res | ConvertTo-Json -Depth 5 | Set-Content -Path $stateFile -Encoding UTF8 -Force
  } catch {}
}
[pscustomobject]$res
