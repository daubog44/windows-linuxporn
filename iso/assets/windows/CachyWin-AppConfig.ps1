# CachyWin v43 - preconfigured apps (Helium, Zed, WezTerm, GlazeWM, Smooth, Starship, RustyFiles, Filee, UniGetUI, Claude Code)
# Run elevated. -Install also installs GlazeWM from C:\Installers\Apps (first boot, AutoSetup).
# Without -Install (weekly maintenance) it only re-applies machine policies and fills in missing user configs:
# user files that already exist are never overwritten, so the user's own edits always win. The only exception is a file
# still identical to the template of a previous release (never edited): it is renewed.
# Templates: C:\Program Files\CachyWin\appconfig\  -> current user + C:\Users\Default (new accounts).
# State: C:\ProgramData\CachyWin\appconfig-last.json
param([switch]$Install)
$ErrorActionPreference = 'Continue'
$cfgDir = 'C:\Program Files\CachyWin\appconfig'
$apps = 'C:\Installers\Apps'
$res = [ordered]@{ version = '43.0'; at = (Get-Date).ToString('o'); heliumPolicy = $false; heliumPrefs = $false; glazewm = $false; glazewmAutostart = $false; filesWritten = 0; filesKept = 0; notes = @() }

# SHA-256 of the templates shipped up to v47
$oldTemplates = @(
  '4EE9E484049820C48C7AA196A7C388EE802A4447E9E4176923BC181E6C77DF71',   # powershell-profile.ps1
  '1C9BE7AA6A8BBD0B7FED2CDF7F64C00EE042C5EBC4079AC488DD5E31503B89BE', 'C4A0D4FE490EE4A9E698552383096996202A9FD4175B265C8BDE08A834D9D497',
  '7E4BF3592994AFD47BDFF3A956EC8399C5C75A0746858D531B371132FCEE73BB',   # wezterm.lua
  '5239395A01B699791B4257CFEA6175C8F17E24636ED462DD8C1615E0FCFA015D', 'BB8F5846D13C3D71C22AA08C0E25C739D63D2CD3CD1B2836ACC75EBA5A608226',
  'E79EA88435189032E69BFE94002933EFAD988F0B7AD491311D32E220B8991532')   # glazewm-config.yaml
function Copy-Template([string]$name, [string]$dst) {
  $src = Join-Path $cfgDir $name
  if (-not (Test-Path $src)) { $script:res.notes += "missing template $name"; return }
  if ((Test-Path $dst) -and (Get-FileHash $dst -EA SilentlyContinue).Hash -notin $oldTemplates) { $script:res.filesKept++; return }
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
  # v48: il browser predefinito e' CachyWin.Helium (stesso Helium, con i flag): senza, Helium chiederebbe di tornare al proprio ProgID
  Set-ItemProperty $hp -Name DefaultBrowserSettingEnabled -Value 0 -Type DWord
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
$map = @((Get-Content "$cfgDir\files.json" -Raw -Encoding UTF8 | ConvertFrom-Json).files)
foreach ($tp in $targets) {
  foreach ($m in $map) { Copy-Template $m.from (Join-Path $tp $m.to) }
  # Claude Code (docs/CLAUDE_CODE.md): solo se l'utente non ha ancora impostazioni o istruzioni sue. Nessun accesso incluso
  $cl = Join-Path $tp '.claude'
  if (-not (Test-Path "$cl\settings.json") -and -not (Test-Path "$cl\CLAUDE.md") -and (Test-Path "$cfgDir\claude")) {
    $null = New-Item -ItemType Directory -Force $cl
    Copy-Item "$cfgDir\claude\*" $cl -Recurse -Force; $res.filesWritten++
  } else { $res.filesKept++ }
  # Obsidian: un vault di esempio (docs/NOTES.md), solo alla prima installazione. Obsidian lo apre da solo per l'utente che installa
  $vault = Join-Path $tp 'Documents\Note'
  if ($Install -and (Test-Path "$cfgDir\notes") -and -not (Test-Path $vault)) {
    $null = New-Item -ItemType Directory -Force $vault; Copy-Item "$cfgDir\notes\*" $vault -Recurse -Force; $res.filesWritten++
    $ob = Join-Path $tp 'AppData\Roaming\obsidian\obsidian.json'
    if ($tp -eq $env:USERPROFILE -and -not (Test-Path $ob)) {
      $null = New-Item -ItemType Directory -Force (Split-Path $ob)
      [IO.File]::WriteAllText($ob, (@{ vaults = @{ 'cachywin00000001' = @{ path = $vault; ts = [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); open = $true } } } | ConvertTo-Json -Depth 4 -Compress))
    }
  }
  # WSL: rende a Windows la memoria che Linux non usa piu'. Si aggiunge solo se la voce manca
  $wc = Join-Path $tp '.wslconfig'
  if ((Test-Path $wc) -and ($w = [IO.File]::ReadAllText($wc)) -notmatch '(?mi)^\s*autoMemoryReclaim\s*=') {
    $w = if ($w -match '(?mi)^\s*\[experimental\]') { $w -replace '(?mi)^(\s*\[experimental\][^\r\n]*)', "`$1`r`nautoMemoryReclaim=gradual" } else { $w.TrimEnd() + "`r`n`r`n[experimental]`r`nautoMemoryReclaim=gradual`r`n" }
    [IO.File]::WriteAllText($wc, $w)
  }
  New-Item -ItemType Directory -Force (Join-Path $tp 'AppData\Roaming\npm') | Out-Null   # npm e UniGetUI danno errore se manca
  # Text Grab: il nome della cartella e' un hash del percorso dell'exe (C:\Program Files\Text-Grab), uguale su ogni PC
  Copy-Template 'text-grab-user.config' (Join-Path $tp 'AppData\Local\Text-Grab\Text-Grab_Url_w1kgfjyw21fy5nzhhch4ejxuqfvqches\4.17.1.0\user.config')
  # UniGetUI: un file vuoto = impostazione attiva. Niente icona residente, aggiornamento da se' e statistiche
  $ug = Join-Path $tp 'AppData\Local\UniGetUI\Configuration'
  if ($Install -or -not (Test-Path $ug)) {
    New-Item -ItemType Directory -Force $ug | Out-Null
    foreach ($n in 'DisableSystemTray', 'DisableAutoUpdateWingetUI', 'DisableTelemetry', 'ShownTelemetryBanner') { New-Item -ItemType File (Join-Path $ug $n) -Force | Out-Null }
  }
}

# UniGetUI e Filee si rimettono in avvio automatico a ogni apertura: spenti come farebbe Impostazioni, App, Avvio (Orbit li riaccende)
if ($Install) {
  $sa = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
  if (-not (Test-Path $sa)) { New-Item $sa -Force | Out-Null }
  foreach ($n in 'WingetUI', 'Filee') { Set-ItemProperty $sa -Name $n -Value ([byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) -Type Binary }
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

# 4) Short launcher names (Win+R, Alt+Space and GlazeWM shell-exec)
$appPaths = @{
  'wezterm-gui.exe' = 'C:\Program Files\WezTerm\wezterm-gui.exe'
  'rustyfiles.exe'  = 'C:\Program Files\RustyFiles\rustyfiles.exe'
  'orbit.exe'       = 'C:\Program Files\CachyWin\orbit.exe'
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
