# CachyWin v44 - WinRust tools around the Smooth shell (docs/WINRUST.md).
#   -Install   first logon, elevated, in the user's session (AutoSetup): offline installer from C:\Installers\Apps
#   -Remove    same context: removes every WinRust component (the session shell is CachyWin-Smooth.ps1's business)
#   (none)     drift check, also as SYSTEM (weekly maintenance / self-heal): keeps the pinned version, repairs nothing per-user
# Not installed on purpose: topbar (Smooth is the bar; images up to v43 had it, -Install removes it), rust-explorer (RustyFiles), rtaskmgr-win32 (Argus is the task manager), rust-shortcuts.
param([switch]$Install, [switch]$Remove)
$ErrorActionPreference = 'Continue'
$version = '0.8.9'
$sha256 = '483504E50015D844014096CC09907E15EB9687ACD47664D4C0257CEBF44CDC19'
# v46: 'photoview' rimosso (duplicato di Oculante, il visore predefinito) - niente visore di riserva
$plugins = @('rust-search', 'rust-settings', 'wiztree', 'wintools', 'debloat', 'purge')
$root = 'C:\ProgramData\CachyWin'
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
$argus = 'C:\Program Files\Argus\argus.exe'
$res = [ordered]@{ version = $version; at = (Get-Date).ToString('o'); mode = 'check'; installer = 'n/a'; rc = $null; components = @(); missing = @(); taskManager = ''; barOff = $false; autoUpdateOff = $false; notes = @() }

function Invoke-WinRust([string]$exe, [string[]]$argv) {
  $p = Start-Process -FilePath $exe -ArgumentList $argv -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(300000)) { try { $p.Kill() } catch {}; $script:res.notes += "timeout: $($argv -join ' ')"; return 258 }
  $p.ExitCode
}
function Find-Installer {
  foreach ($c in @("C:\Installers\Apps\WinRust-$version.exe", "$root\WinRust-$version.exe")) {
    if (Test-Path $c) {
      if ((Get-FileHash $c -Algorithm SHA256).Hash -eq $sha256) { $script:res.installer = 'sha256 ok'; return $c }
      $script:res.installer = 'sha256 MISMATCH'; $script:res.notes += "refused: $c"
    }
  }
}

if ($Install) {
  $res.mode = 'install'
  $exe = Find-Installer
  if ($exe) {
    # images up to v41 had its task manager
    if (Test-Path 'C:\Program Files\rtaskmgr') { $null = Invoke-WinRust $exe @('uninstall', 'rtaskmgr-win32') }
    if (Test-Path 'C:\Program Files\topbar') { $null = Invoke-WinRust $exe @('uninstall', 'topbar') }
    # v46: photoview rimosso (duplicato di Oculante): togli un eventuale residuo da immagini precedenti
    if (Test-Path 'C:\Program Files\photoview') { $null = Invoke-WinRust $exe @('uninstall', 'photoview') }
    $res.rc = Invoke-WinRust $exe (@('install') + $plugins + '--yes')
    # kept for -Remove and repairs: C:\Installers is deleted at the end of AutoSetup
    if ($exe -notlike "$root\*") { Copy-Item $exe "$root\WinRust-$version.exe" -Force }
    foreach ($n in 'topbar', 'reshell') { Get-ScheduledTask -TaskName $n -TaskPath '\' -EA SilentlyContinue | Disable-ScheduledTask | Out-Null; Stop-Process -Name $n -Force -EA SilentlyContinue }
  } elseif ($res.installer -eq 'n/a') { $res.notes += 'installer not shipped' }
}
if ($Remove) {
  $res.mode = 'remove'
  $exe = Find-Installer
  if ($exe) { $res.rc = Invoke-WinRust $exe @('rollback', '--yes') }
}

# Ctrl+Shift+Esc and taskmgr.exe open Argus; Orbit can give Windows' own back (then there is no Debugger value: left alone)
$tm = "$((Get-ItemProperty "$ifeo\taskmgr.exe" -Name Debugger -EA SilentlyContinue).Debugger)"
if ((Test-Path $argus) -and ($Install -or $tm -like '*rtaskmgr*')) {
  New-Item "$ifeo\taskmgr.exe" -Force -EA SilentlyContinue | Out-Null
  Set-ItemProperty "$ifeo\taskmgr.exe" -Name Debugger -Value $argus -Type String
}
$res.taskManager = "$((Get-ItemProperty "$ifeo\taskmgr.exe" -Name Debugger -EA SilentlyContinue).Debugger)"

# This image has no System32\notepad.exe, so "notepad" would not start at all: the name points to WinRust's (IFEO picks the page)
$np = 'C:\Program Files\CachyWin\bin\notepad.exe'; $wt = 'C:\Program Files\wintools\wintools.exe'
if ($Install -and (Test-Path $wt) -and -not (Test-Path "$env:WINDIR\System32\notepad.exe")) {
  New-Item -ItemType Directory -Force (Split-Path $np) | Out-Null
  Remove-Item $np -Force -EA SilentlyContinue; $null = New-Item -ItemType HardLink -Path $np -Target $wt
}
if ($Remove) { Remove-Item $np -Force -EA SilentlyContinue }

# images up to v43: topbar appended a block to every user's Microsoft.PowerShell_profile.ps1: its `Get-Command zoxide` (not shipped) scans all
# modules, +1.1 s at every terminal start, and it turned `cat` into bat. ll & co. are already in our profile.ps1.
$block = '(?s)\r?\n?# >>> topbar >>>.*?# <<< topbar <<<[ \t]*(\r?\n)?'
$res.profilesCleaned = 0
foreach ($pf in Get-ChildItem 'C:\Users\*\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1' -EA SilentlyContinue) {
  try {
    $txt = [IO.File]::ReadAllText($pf.FullName)
    if ($txt -notmatch $block) { continue }
    $txt = $txt -replace $block, ''
    if ($txt.Trim()) { [IO.File]::WriteAllText($pf.FullName, $txt) } else { Remove-Item $pf.FullName -Force }
    $res.profilesCleaned++
  } catch { $res.notes += "profile: $($_.Exception.Message)" }
}

# Pinned version: the hourly SYSTEM updater would replace the tested binaries from the network.
$t = Get-ScheduledTask -TaskName 'WinRust-update' -EA SilentlyContinue
if ($t -and $t.State -ne 'Disabled') { $t | Disable-ScheduledTask -EA SilentlyContinue | Out-Null; $t = Get-ScheduledTask -TaskName 'WinRust-update' -EA SilentlyContinue }
$res.autoUpdateOff = (-not $t) -or ($t.State -eq 'Disabled')
$res.barOff = @(Get-ScheduledTask -TaskName 'topbar', 'reshell' -EA SilentlyContinue | Where-Object State -ne 'Disabled').Count -eq 0
$pf = 'C:\Program Files'
$files = [ordered]@{ 'rust-search' = "$pf\rs-search\rs.exe"; 'rust-settings' = "$pf\rust-settings\rust-settings.exe"; 'wiztree' = "$pf\winrust-disk\wiztree.exe"
  'wintools' = "$pf\wintools\wintools.exe"; 'debloat' = "$pf\debloat\debloat.exe"; 'purge' = "$pf\purge\purge.exe" }
$res.components = @($files.Keys | Where-Object { Test-Path $files[$_] })
$res.missing = @($files.Keys | Where-Object { -not (Test-Path $files[$_]) })
New-Item -ItemType Directory -Force -Path $root | Out-Null
$name = if ($res.mode -eq 'check') { 'winrust-check-last.json' } else { 'winrust-last.json' }
$res | ConvertTo-Json -Depth 3 | Set-Content (Join-Path $root $name) -Encoding UTF8
[pscustomobject]$res
