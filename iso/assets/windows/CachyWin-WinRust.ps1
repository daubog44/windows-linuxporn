# CachyWin v40 - WinRust shell (topbar, rust-search, rtaskmgr-win32, rust-settings) instead of the Explorer shell.
#   -Install   first logon, elevated, in the user's session (AutoSetup): offline installer from C:\Installers\Apps
#   -Rollback  same context: Explorer is the shell again and the WinRust components are removed
#   (none)     drift check, also as SYSTEM (weekly maintenance / self-heal): keeps the pinned version, repairs nothing per-user
# Not installed on purpose: rust-explorer (RustyFiles is the file manager), wintools, photoview, wiztree, rust-shortcuts,
# debloat, purge. The shell value is per user (HKCU): other accounts keep Explorer, which stays on disk untouched.
param([switch]$Install, [switch]$Rollback)
$ErrorActionPreference = 'Continue'
$version = '0.8.9'
$sha256 = '483504E50015D844014096CC09907E15EB9687ACD47664D4C0257CEBF44CDC19'
$plugins = @('topbar', 'rust-search', 'rtaskmgr-win32', 'rust-settings')
$root = 'C:\ProgramData\CachyWin'
$shellExe = 'C:\Program Files\CachyWin\cachywin-shell.exe'
$bar = 'C:\Program Files\topbar\topbar.exe'
$wl = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
$res = [ordered]@{ version = $version; at = (Get-Date).ToString('o'); mode = 'check'; installer = 'n/a'; rc = $null; components = @(); shell = ''; autoUpdateOff = $false; notes = @() }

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
    $res.rc = Invoke-WinRust $exe (@('install') + $plugins + '--yes')
    # without Explorer Windows paints the desktop itself, from BMP files only (cachywin-shell sets it at sign-in)
    try {
      $src = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').Wallpaper
      if ($src -and (Test-Path $src)) {
        Add-Type -AssemblyName System.Drawing
        New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\CachyWin" | Out-Null
        $img = [Drawing.Image]::FromFile($src)
        $k = [math]::Min([double]1, 1920 / $img.Width)
        $bmp = New-Object Drawing.Bitmap ([int]($img.Width * $k)), ([int]($img.Height * $k)), ([Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $g = [Drawing.Graphics]::FromImage($bmp); $g.InterpolationMode = 'HighQualityBicubic'
        $g.DrawImage($img, 0, 0, $bmp.Width, $bmp.Height)
        $bmp.Save("$env:LOCALAPPDATA\CachyWin\wallpaper.bmp", [Drawing.Imaging.ImageFormat]::Bmp)
        $g.Dispose(); $bmp.Dispose(); $img.Dispose()
      }
    } catch { $res.notes += "wallpaper: $($_.Exception.Message)" }
    # kept for -Rollback: C:\Installers is deleted at the end of AutoSetup
    if ($exe -notlike "$root\*") { Copy-Item $exe "$root\WinRust-$version.exe" -Force }
    if ((Test-Path $bar) -and (Test-Path $shellExe)) {
      if (-not (Test-Path $wl)) { New-Item -Path $wl -Force | Out-Null }
      Set-ItemProperty $wl -Name Shell -Value "`"$shellExe`"" -Type String
    } else { $res.notes += 'topbar or cachywin-shell missing: Explorer stays the shell' }
  } elseif ($res.installer -eq 'n/a') { $res.notes += 'installer not shipped' }
}
if ($Rollback) {
  $res.mode = 'rollback'
  Remove-ItemProperty $wl -Name Shell -EA SilentlyContinue
  Stop-Process -Name cachywin-shell -Force -EA SilentlyContinue
  $exe = Find-Installer
  if ($exe) { $res.rc = Invoke-WinRust $exe @('rollback', '--yes') }
}

# topbar appends a block to every user's Microsoft.PowerShell_profile.ps1: its `Get-Command zoxide` (not shipped) scans all
# modules, +1.1 s at every terminal start, and it turns `cat` into bat. ll & co. are already in our profile.ps1.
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
$files = [ordered]@{ 'topbar' = $bar; 'rust-search' = 'C:\Program Files\rs-search\rs.exe'; 'rtaskmgr-win32' = 'C:\Program Files\rtaskmgr\rtaskmgr-win32.exe'; 'rust-settings' = 'C:\Program Files\rust-settings\rust-settings.exe'; 'cachywin-shell' = $shellExe }
$res.components = @($files.Keys | Where-Object { Test-Path $files[$_] })
$res.shell = "$((Get-ItemProperty $wl -Name Shell -EA SilentlyContinue).Shell)"
New-Item -ItemType Directory -Force -Path $root | Out-Null
$name = if ($res.mode -eq 'check') { 'winrust-check-last.json' } else { 'winrust-last.json' }
$res | ConvertTo-Json -Depth 3 | Set-Content (Join-Path $root $name) -Encoding UTF8
[pscustomobject]$res
