# CachyWin v44 - shell di sessione dell'utente: Smooth con cachywin-shell, senza Explorer (docs/SHELL.md). Vale dal prossimo accesso.
#   -Mode hybrid     la imposta (anche per chi usava i modi explore e rollback, tolti nella v44)
#   (niente)         stato attuale
# Se Smooth non parte, cachywin-shell apre Explorer da solo. Eseguire dallo stesso utente. Gli altri account tengono Explorer.
param([ValidateSet('hybrid', 'status')][string]$Mode = 'status', [switch]$SignOut)
$ErrorActionPreference = 'Stop'
$smooth = 'C:\Program Files\Smooth\smooth.exe'
$shell = 'C:\Program Files\CachyWin\cachywin-shell.exe'
$cfg = Join-Path $env:LOCALAPPDATA 'Smooth\config.toml'
$template = Join-Path $PSScriptRoot 'appconfig\smooth-config.toml'
$wl = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

try {
  if ($Mode -eq 'hybrid') {
    if (-not (Test-Path $smooth)) { throw 'Smooth non e'' installato (Orbit, Aggiornamenti, Ripristina)' }
    if (-not (Test-Path $shell)) { throw 'manca cachywin-shell.exe (Orbit, Aggiornamenti, Ripara)' }
    if (-not (Test-Path $wl)) { $null = New-Item $wl -Force }
    if (-not (Test-Path $cfg)) { $null = New-Item -ItemType Directory -Force (Split-Path $cfg); Copy-Item $template $cfg }
    Set-ItemProperty $wl -Name Shell -Value "`"$shell`"" -Type String
    Remove-ItemProperty $run -Name Smooth -EA SilentlyContinue   # avvio del vecchio modo explore: ora la apre cachywin-shell
  }
  $on = "$((Get-ItemProperty $wl -Name Shell -EA SilentlyContinue).Shell)" -like '*cachywin-shell.exe*'
  "Shell: $(if ($on) { 'Smooth senza Explorer (hybrid)' } else { 'Explorer (explorer)' })$(if ($Mode -ne 'status') { '. Vale dal prossimo accesso.' })"
  if ($SignOut -and $Mode -ne 'status') { & "$env:WINDIR\System32\logoff.exe" }
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
