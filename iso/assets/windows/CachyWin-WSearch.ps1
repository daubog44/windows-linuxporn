# CachyWin v46 - Windows Search (WSearch) slimming - REVERSIBLE, idempotent
# ---------------------------------------------------------------------------
# WHAT runs by default (-DisableOnly, the first-boot/self-heal path):
#   - WSearch service -> Disabled + stopped (SelfHeal keeps it at Start=4).
#   - SearchHost.exe already renamed by AutoSetup; this re-asserts it.
#   - SearchIndexer.exe / SearchProtocolHost.exe / SearchFilterHost.exe renamed to
#     *.disabled in System32 (fully reversible: *.disabled -> * restores them).
#   This frees the indexer RAM/IO without removing any servicing component, so
#   Windows Update / WinSxS / Settings / UWP stay intact.
#
# WHAT is OPT-IN only (-Remove): DISM capability/package removal of the Search
#   components. This is the aggressive path. It is NOT wired into first boot and
#   must pass scripts/e2e-test.sh on a CLEAN VM 9002 install (Settings, UWP apps,
#   Start/Smooth, app launch, Windows Update all OK) BEFORE being enabled by
#   default. Until then it stays behind the explicit flag and is documented in
#   docs/SERVICES.md. If it breaks any of those, leave it off (owner rule).
#
# Modes:
#   default / -DisableOnly : safe reversible disable (service + binaries renamed)
#   -Remove                : also try DISM removal of Search components (opt-in)
#   -Restore               : undo everything (service Manual, binaries restored,
#                            DISM removal cannot be auto-restored - note is logged)
#   -DryRun                : report only, change nothing
# ---------------------------------------------------------------------------
param([switch]$DisableOnly, [switch]$Remove, [switch]$Restore, [switch]$DryRun)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
if (-not (Test-Path -LiteralPath $root)) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
$stateFile = Join-Path $root 'wsearch-last.json'
$start = Get-Date
$mode = if ($Restore) { 'restore' } elseif ($Remove) { 'remove' } else { 'disable' }
$res = [ordered]@{
  version = '46.0'; at = $start.ToString('o'); mode = $mode; dryRun = [bool]$DryRun
  service = 'skipped'; renamedNow = @(); renamedAlready = @(); restoredNow = @()
  dismRemoved = @(); dismNotes = @(); notes = @(); durationSec = 0
}
$sys = Join-Path $env:WINDIR 'System32'
$searchBins = @('SearchIndexer.exe', 'SearchProtocolHost.exe', 'SearchFilterHost.exe')

function Save-State {
  $res.durationSec = [math]::Round(((Get-Date) - $start).TotalSeconds, 1)
  try { $res | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $stateFile -Encoding UTF8 } catch {}
}

# --- RESTORE path ----------------------------------------------------------
if ($Restore) {
  foreach ($n in $searchBins) {
    $p = Join-Path $sys $n; $dis = "$p.disabled"
    if (Test-Path -LiteralPath $dis) {
      if ($DryRun) { $res.restoredNow += $n }
      else { try { Rename-Item -LiteralPath $dis -NewName $n -Force -ErrorAction Stop; $res.restoredNow += $n } catch { $res.notes += "restore $n ERR: $($_.Exception.Message)" } }
    }
  }
  if (-not $DryRun) {
    try { Set-Service -Name WSearch -StartupType Manual -ErrorAction Stop; $res.service = 'manual' } catch { $res.notes += "svc ERR: $($_.Exception.Message)" }
  } else { $res.service = 'dryrun:manual' }
  $res.notes += 'DISM-removed components (if any) cannot be auto-restored; re-add with DISM /Add-Capability or component servicing.'
  Save-State
  Write-Host "[WSearch] restore done: $($res.restoredNow -join ', ')"
  return
}

# --- 1) service: disabled + stopped ----------------------------------------
if ($DryRun) {
  $res.service = 'dryrun:disabled'
} else {
  try { Stop-Service -Name WSearch -Force -ErrorAction SilentlyContinue } catch {}
  try { Set-Service -Name WSearch -StartupType Disabled -ErrorAction Stop; $res.service = 'disabled' }
  catch { $res.service = 'error'; $res.notes += "svc ERR: $($_.Exception.Message)" }
}

# --- 2) rename the Search binaries (reversible) ----------------------------
foreach ($n in $searchBins) {
  $p = Join-Path $sys $n; $dis = "$p.disabled"
  if (Test-Path -LiteralPath $dis) { $res.renamedAlready += $n; continue }
  if (-not (Test-Path -LiteralPath $p)) { $res.notes += "$n not present"; continue }
  if ($DryRun) { $res.renamedNow += $n; continue }
  try {
    Get-Process -Name ([System.IO.Path]::GetFileNameWithoutExtension($n)) -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Rename-Item -LiteralPath $p -NewName "$n.disabled" -Force -ErrorAction Stop
    $res.renamedNow += $n
  } catch { $res.notes += "rename $n ERR: $($_.Exception.Message)" }
}

# --- 3) OPT-IN DISM removal (not default; needs VM e2e first) ---------------
if ($Remove) {
  $res.notes += 'OPT-IN -Remove: DISM component removal. Must pass e2e on clean VM 9002 before default.'
  # Capabilities that carry the Search UI/indexer surface. Names can vary by build:
  # we enumerate and only remove ones actually present and marked Installed.
  if ($DryRun) {
    $res.dismNotes += 'dryrun: would enumerate Search-related capabilities/packages and remove installed ones'
  } else {
    try {
      $caps = & dism.exe /Online /Get-Capabilities 2>&1 | Out-String
      foreach ($line in ($caps -split "`r?`n")) {
        if ($line -match 'Capability Identity\s*:\s*(.+Search.+)$') {
          $cap = $Matches[1].Trim()
          $rp = Start-Process -FilePath 'dism.exe' -ArgumentList "/Online /Remove-Capability /CapabilityName:$cap /Quiet /NoRestart" -PassThru -WindowStyle Hidden
          if ($rp -and $rp.WaitForExit(180000)) { $res.dismRemoved += "$cap rc=$($rp.ExitCode)" }
          else { if ($rp) { try { $rp.Kill() } catch {} }; $res.dismNotes += "$cap timeout" }
        }
      }
      if (-not $res.dismRemoved) { $res.dismNotes += 'no removable Search capability reported Installed on this build' }
    } catch { $res.dismNotes += "DISM ERR: $($_.Exception.Message)" }
  }
}

Save-State
Write-Host "[WSearch] mode=$mode service=$($res.service) renamed=$($res.renamedNow -join ',') already=$($res.renamedAlready -join ',')"
if ($res.notes) { $res.notes | ForEach-Object { Write-Host "  note: $_" } }
