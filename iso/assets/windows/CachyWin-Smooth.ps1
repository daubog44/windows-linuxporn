# CachyWin v46 - shell di sessione dell'utente: Smooth con cachywin-shell, senza Explorer (docs/SHELL.md). Vale dal prossimo accesso.
#   -Mode hybrid     la imposta (anche per chi usava i modi explore e rollback, tolti nella v44); semina i pin della barra
#   -Pins            riscrive solo i pin della barra Smooth (RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit, Impostazioni)
#   (niente)         stato attuale
# Se Smooth non parte, cachywin-shell apre Explorer da solo. Eseguire dallo stesso utente. Gli altri account tengono Explorer.
param([ValidateSet('hybrid', 'status')][string]$Mode = 'status', [switch]$Pins, [switch]$SignOut)
$ErrorActionPreference = 'Stop'
$smooth = 'C:\Program Files\Smooth\smooth.exe'
$shell = 'C:\Program Files\CachyWin\cachywin-shell.exe'
$cfg = Join-Path $env:LOCALAPPDATA 'Smooth\config.toml'
$template = Join-Path $PSScriptRoot 'appconfig\smooth-config.toml'
$wl = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

# v46: i pin della barra Smooth. Gli id sono i percorsi reali degli eseguibili (Smooth accetta un percorso che contiene ":\"
# come id diretto) piu' l'AUMID delle Impostazioni di Windows. Per utente: Zed/Helium/Heronite stanno in LOCALAPPDATA.
# Ordine richiesto dal proprietario: RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit, Impostazioni.
# v48: Helium si avvia dal suo collegamento Start, che punta a cachywin-helium.exe (i flag per la memoria). L'id e' l'AppUserModelID del
# collegamento, lo stesso delle finestre: cosi' il pin e le finestre restano una cosa sola. Se il collegamento non e' il nostro: il percorso.
function Get-HeliumPin([string]$exe) {
  $dir = [Environment]::GetFolderPath('Programs')
  try {
    if ((New-Object -ComObject WScript.Shell).CreateShortcut("$dir\Helium.lnk").TargetPath -like '*\cachywin-helium.exe') {
      $id = (New-Object -ComObject Shell.Application).Namespace($dir).ParseName('Helium.lnk').ExtendedProperty('System.AppUserModel.ID')
      if ($id) { return $id }
    }
  } catch {}
  $exe
}
function Get-SmoothPins {
  $cands = [ordered]@{
    rustyfiles = Join-Path $env:ProgramFiles 'RustyFiles\rustyfiles.exe'
    wezterm    = Join-Path $env:ProgramFiles 'WezTerm\wezterm-gui.exe'
    zed        = Join-Path $env:LOCALAPPDATA 'Programs\Zed\Zed.exe'
    helium     = Join-Path $env:LOCALAPPDATA 'imput\Helium\Application\chrome.exe'
    heronite   = Join-Path $env:LOCALAPPDATA 'Programs\Heronite\heronite-rs.exe'
    orbit      = Join-Path $env:ProgramFiles 'CachyWin\orbit.exe'
  }
  $pins = @()
  foreach ($n in $cands.Keys) { if (Test-Path $cands[$n]) { $pins += if ($n -eq 'helium') { Get-HeliumPin $cands[$n] } else { $cands[$n] } } }
  # Impostazioni di Windows: id AppsFolder (niente ":\", Smooth lo apre via shell:AppsFolder)
  $pins += 'windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel'
  $pins
}

# Scrive la riga "pins = [...]" (stringhe letterali TOML, apici singoli: i backslash di Windows non vanno interpretati)
# subito dopo l'intestazione [bar] del config, togliendo un'eventuale riga pins precedente.
function Set-SmoothPins([string]$path) {
  if (-not (Test-Path $path)) { return $false }
  $pins = Get-SmoothPins
  $line = 'pins = [' + (($pins | ForEach-Object { "'" + $_ + "'" }) -join ', ') + ']'
  $lines = @(Get-Content -LiteralPath $path)
  $out = [Collections.Generic.List[string]]::new()
  $inBar = $false; $wrote = $false
  foreach ($l in $lines) {
    if ($l -match '^\s*\[') {
      # cambio sezione: se eravamo in [bar] e non abbiamo ancora scritto i pin, falli ora
      if ($inBar -and -not $wrote) { $out.Add($line); $wrote = $true }
      $inBar = ($l -match '^\s*\[bar\]\s*$')
      $out.Add($l)
      continue
    }
    if ($inBar -and $l -match '^\s*pins\s*=') { continue }   # toglie la vecchia riga pins
    $out.Add($l)
    if ($inBar -and -not $wrote) { $out.Add($line); $wrote = $true }
  }
  if ($inBar -and -not $wrote) { $out.Add($line); $wrote = $true }
  if (-not $wrote) { $out.Add('[bar]'); $out.Add($line) }   # nessuna sezione [bar]: la crea
  Set-Content -LiteralPath $path -Value $out -Encoding UTF8
  $true
}

try {
  if ($Pins) {
    if (-not (Test-Path $cfg)) {
      if (-not (Test-Path $template)) { throw 'manca il template smooth-config.toml' }
      $null = New-Item -ItemType Directory -Force (Split-Path $cfg); Copy-Item $template $cfg
    }
    $null = Set-SmoothPins $cfg
    "Pin della barra Smooth aggiornati: $((Get-SmoothPins).Count) voci"
    exit 0
  }
  if ($Mode -eq 'hybrid') {
    if (-not (Test-Path $smooth)) { throw 'Smooth non e'' installato (Orbit, Aggiornamenti, Ripristina)' }
    if (-not (Test-Path $shell)) { throw 'manca cachywin-shell.exe (Orbit, Aggiornamenti, Ripara)' }
    if (-not (Test-Path $wl)) { $null = New-Item $wl -Force }
    $fresh = $false
    if (-not (Test-Path $cfg)) { $null = New-Item -ItemType Directory -Force (Split-Path $cfg); Copy-Item $template $cfg; $fresh = $true }
    Set-ItemProperty $wl -Name Shell -Value "`"$shell`"" -Type String
    Remove-ItemProperty $run -Name Smooth -EA SilentlyContinue   # avvio del vecchio modo explore: ora la apre cachywin-shell
    # v46: semina i pin durante il primo avvio (Smooth non e' ancora la shell: lo diventa dal prossimo accesso, e
    # non e' in Run - cosi' la scrittura su disco resta e Smooth la carica all'avvio). Semina se: prima creazione,
    # oppure manca la riga pins, oppure ci sono solo i pin statici del template e mancano quelli per-utente
    # (Zed/Helium/Heronite): Set-SmoothPins risolve i percorsi per-utente e completa l'elenco. Non tocca re-run
    # successivi con l'elenco gia' completo (rispetta le scelte dell'utente).
    $needSeed = $fresh
    if (-not $needSeed) {
      $raw = ''; try { $raw = Get-Content $cfg -Raw -EA Stop } catch {}
      if ($raw -notmatch '(?m)^\s*pins\s*=\s*\[') { $needSeed = $true }
      elseif (($raw -notmatch 'Heronite') -and (Test-Path (Join-Path $env:LOCALAPPDATA 'Programs\Heronite\heronite-rs.exe'))) { $needSeed = $true }
    }
    if ($needSeed) { $null = Set-SmoothPins $cfg }
  }
  $on = "$((Get-ItemProperty $wl -Name Shell -EA SilentlyContinue).Shell)" -like '*cachywin-shell.exe*'
  "Shell: $(if ($on) { 'Smooth senza Explorer (hybrid)' } else { 'Explorer (explorer)' })$(if ($Mode -ne 'status') { '. Vale dal prossimo accesso.' })"
  if ($SignOut -and $Mode -ne 'status') { & "$env:WINDIR\System32\logoff.exe" }
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
