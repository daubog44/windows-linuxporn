# CachyWin v39 - preconfigured apps (Helium, Zed, WezTerm, Lite XL, GlazeWM, Everything, MPC-HC)
# Run elevated. -Install also installs GlazeWM from C:\Installers\Apps (first boot, AutoSetup).
# Without -Install (weekly maintenance) it only re-applies machine policies and fills in missing user configs:
# user files that already exist are never overwritten, so the user's own edits always win.
# Templates: C:\Program Files\CachyWin\appconfig\  -> current user + C:\Users\Default (new accounts).
# State: C:\ProgramData\CachyWin\appconfig-last.json
param([switch]$Install)
$ErrorActionPreference = 'Continue'
$cfgDir = 'C:\Program Files\CachyWin\appconfig'
$apps = 'C:\Installers\Apps'
$res = [ordered]@{ version = '39.0'; at = (Get-Date).ToString('o'); heliumPolicy = $false; heliumPrefs = $false; glazewm = $false; glazewmAutostart = $false; mpcHc = $false; filesWritten = 0; filesKept = 0; notes = @() }

function Copy-Template([string]$name, [string]$dst) {
  $src = Join-Path $cfgDir $name
  if (-not (Test-Path $src)) { $script:res.notes += "missing template $name"; return }
  if (Test-Path $dst) { $script:res.filesKept++; return }
  New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
  Copy-Item $src $dst -Force
  $script:res.filesWritten++
}

# 1) Helium (Chromium): machine policies = the owner's tuned profile.
#    Mandatory: Memory Saver on at maximum savings (2 = aggressive), no background mode.
#    Recommended (user can change): DuckDuckGo search + suggestions.
try {
  $hp = 'HKLM:\SOFTWARE\Policies\Helium'
  $hr = "$hp\Recommended"
  New-Item -Path $hr -Force | Out-Null
  Set-ItemProperty $hp -Name HighEfficiencyModeEnabled -Value 1 -Type DWord
  Set-ItemProperty $hp -Name MemorySaverModeSavings -Value 2 -Type DWord
  Set-ItemProperty $hp -Name BackgroundModeEnabled -Value 0 -Type DWord
  Set-ItemProperty $hr -Name DefaultSearchProviderEnabled -Value 1 -Type DWord
  Set-ItemProperty $hr -Name DefaultSearchProviderName -Value 'DuckDuckGo' -Type String
  Set-ItemProperty $hr -Name DefaultSearchProviderKeyword -Value 'duckduckgo.com' -Type String
  Set-ItemProperty $hr -Name DefaultSearchProviderSearchURL -Value 'https://duckduckgo.com/?q={searchTerms}' -Type String
  Set-ItemProperty $hr -Name DefaultSearchProviderSuggestURL -Value 'https://duckduckgo.com/ac/?q={searchTerms}&type=list' -Type String
  Set-ItemProperty $hr -Name SearchSuggestEnabled -Value 1 -Type DWord
  $res.heliumPolicy = $true
} catch { $res.notes += "Helium policy ERR: $($_.Exception.Message)" }

# Helium UI prefs (zen mode, vertical tabs, grayscale dark theme...) apply when a profile is first created:
# initial_preferences next to chrome.exe of every per-user install.
foreach ($prof in Get-ChildItem 'C:\Users' -Directory -EA SilentlyContinue) {
  $hApp = Join-Path $prof.FullName 'AppData\Local\imput\Helium\Application'
  if (Test-Path (Join-Path $hApp 'chrome.exe')) {
    Copy-Template 'helium-initial_preferences.json' (Join-Path $hApp 'initial_preferences')
    $res.heliumPrefs = $true
  }
}

# 2) Per-user configs: every existing account + Default profile (future accounts)
# (maintenance runs as SYSTEM: real profiles are enumerated, systemprofile is never a target)
$targets = @('C:\Users\Default') + @(Get-ChildItem 'C:\Users' -Directory -Force -EA SilentlyContinue |
  Where-Object { $_.Name -notin @('Public','Default','Default User','All Users') -and (Test-Path (Join-Path $_.FullName 'NTUSER.DAT')) } |
  ForEach-Object FullName) | Where-Object { Test-Path $_ } | Select-Object -Unique
foreach ($tp in $targets) {
  Copy-Template 'zed-settings.json'   (Join-Path $tp 'AppData\Roaming\Zed\settings.json')
  Copy-Template 'wezterm.lua'         (Join-Path $tp '.wezterm.lua')
  Copy-Template 'litexl-init.lua'     (Join-Path $tp '.config\lite-xl\init.lua')
  Copy-Template 'glazewm-config.yaml' (Join-Path $tp '.glzr\glazewm\config.yaml')
  Copy-Template 'everything.ini'      (Join-Path $tp 'AppData\Roaming\Everything\Everything.ini')
  Copy-Template 'powershell-profile.ps1' (Join-Path $tp 'Documents\WindowsPowerShell\profile.ps1')
}

# MPC-HC (registry mode, HKCU\Software\MPC-HC\MPC-HC\Settings): no update check, dark theme, resume position.
# First boot only (current user + Default hive); values the user already has are not touched.
if ($Install) {
  $mpcVals = [ordered]@{ UpdaterAutoCheck = 0; MPCTheme = 1; RememberFilePos = 1; LimitWindowProportions = 1 }
  $hives = @('HKCU')
  & reg.exe load HKU\CachyWinDefaultAC 'C:\Users\Default\NTUSER.DAT' 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) { $hives += 'HKU\CachyWinDefaultAC' }
  foreach ($h in $hives) {
    $k = "$h\Software\MPC-HC\MPC-HC\Settings"
    foreach ($n in $mpcVals.Keys) {
      & reg.exe query $k /v $n 2>&1 | Out-Null
      if ($LASTEXITCODE -ne 0) { & reg.exe add $k /v $n /t REG_DWORD /d $mpcVals[$n] /f 2>&1 | Out-Null }
    }
  }
  if ($hives -contains 'HKU\CachyWinDefaultAC') { [gc]::Collect(); & reg.exe unload HKU\CachyWinDefaultAC 2>&1 | Out-Null }
  $res.mpcHc = $true
}

# 3) GlazeWM (Rust tiling WM): install from the offline MSI, start at every logon (machine Run key)
$gwExe = 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe'
if ($Install -and -not (Test-Path $gwExe)) {
  $msi = Get-ChildItem $apps -Filter 'standalone-glazewm-*-x64.msi' -EA SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
  if ($msi) {
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$($msi.FullName)`" /qn /norestart" -Wait -PassThru
    if ($p.ExitCode -ne 0) { $res.notes += "GlazeWM msi rc=$($p.ExitCode)" }
  } else { $res.notes += 'GlazeWM msi not shipped' }
}
$res.glazewm = Test-Path $gwExe
if ($res.glazewm) {
  $run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
  if (-not (Test-Path $run)) { New-Item -Path $run -Force | Out-Null }   # ReviOS ships without the HKLM Run key
  Set-ItemProperty $run -Name 'GlazeWM' -Value "`"$gwExe`"" -Type String
  $res.glazewmAutostart = ((Get-ItemProperty $run -Name GlazeWM -EA SilentlyContinue).GlazeWM -like '*glazewm.exe*')
}

# 4) Short launcher names (Win+R and GlazeWM shell-exec): wezterm-gui, rustyfiles, lite-xl, everything, cachywin-control
$appPaths = @{
  'wezterm-gui.exe' = 'C:\Program Files\WezTerm\wezterm-gui.exe'
  'rustyfiles.exe'  = 'C:\Program Files\RustyFiles\rustyfiles.exe'
  'lite-xl.exe'     = 'C:\Program Files\LiteXL\lite-xl.exe'
  'everything.exe'  = 'C:\Program Files\Everything\Everything.exe'
  'cachywin-control.exe' = 'C:\Program Files\CachyWin\cachywin-control.exe'
}
foreach ($k in $appPaths.Keys) {
  if (Test-Path $appPaths[$k]) {
    $key = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$k"
    New-Item -Path $key -Force | Out-Null
    Set-ItemProperty -Path $key -Name '(default)' -Value $appPaths[$k]
  }
}

New-Item -ItemType Directory -Force -Path 'C:\ProgramData\CachyWin' | Out-Null
$res | ConvertTo-Json -Depth 3 | Set-Content 'C:\ProgramData\CachyWin\appconfig-last.json' -Encoding UTF8
[pscustomobject]$res
