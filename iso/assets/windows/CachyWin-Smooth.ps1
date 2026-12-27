# CachyWin v42 - scelta della shell di sessione dell'utente (docs/SHELL.md). Vale dal prossimo accesso.
#   -Mode hybrid     predefinita: Smooth con cachywin-shell, senza Explorer
#   -Mode explore    Explorer con la barra Smooth al posto di quella di Windows (~160 MB in piu')
#   -Mode rollback   Explorer con la barra di WinRust, senza Smooth
#   (niente)         stato attuale
# Eseguire elevato (le attivita' pianificate di WinRust sono di sistema), dallo stesso utente. Gli altri account tengono Explorer.
param([ValidateSet('hybrid', 'explore', 'rollback', 'status')][string]$Mode = 'status', [switch]$SignOut)
$ErrorActionPreference = 'Stop'
$smooth = 'C:\Program Files\Smooth\smooth.exe'
$shell = 'C:\Program Files\CachyWin\cachywin-shell.exe'
$cfg = Join-Path $env:LOCALAPPDATA 'Smooth\config.toml'
$template = Join-Path $PSScriptRoot 'appconfig\smooth-config.toml'
$wl = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

function Get-ShellMode {
  $sh = "$((Get-ItemProperty $wl -Name Shell -EA SilentlyContinue).Shell)"
  if ($sh -like '*cachywin-shell.exe*') { 'hybrid' }
  elseif ((Get-ItemProperty $run -Name Smooth -EA SilentlyContinue).Smooth) { 'explore' }
  else { 'explorer' }
}
function Set-Bar([bool]$on) {
  foreach ($n in 'topbar', 'reshell') {
    $t = Get-ScheduledTask -TaskName $n -TaskPath '\' -EA SilentlyContinue
    if ($t -and $on) { $null = $t | Enable-ScheduledTask } elseif ($t) { $null = $t | Disable-ScheduledTask }
  }
}
try {
  if ($Mode -ne 'status') {
    if ($Mode -ne 'rollback' -and -not (Test-Path $smooth)) { throw 'Smooth non e'' installato (Orbit, Aggiornamenti, Ripristina)' }
    if ($Mode -eq 'hybrid' -and -not (Test-Path $shell)) { throw 'manca cachywin-shell.exe (Orbit, Aggiornamenti, Ripara)' }
    foreach ($k in $wl, $run) { if (-not (Test-Path $k)) { $null = New-Item $k -Force } }
    if ($Mode -ne 'rollback' -and -not (Test-Path $cfg)) { $null = New-Item -ItemType Directory -Force (Split-Path $cfg); Copy-Item $template $cfg }
    Set-Bar ($Mode -eq 'rollback')
    # prima cio' che serve al nuovo modo, poi si toglie il vecchio: se si interrompe resta sempre una shell valida
    if ($Mode -eq 'hybrid') { Set-ItemProperty $wl -Name Shell -Value "`"$shell`"" -Type String } else { Remove-ItemProperty $wl -Name Shell -EA SilentlyContinue }
    if ($Mode -eq 'explore') { Set-ItemProperty $run -Name Smooth -Value "`"$smooth`"" -Type String } else { Remove-ItemProperty $run -Name Smooth -EA SilentlyContinue }
  }
  $now = Get-ShellMode
  $names = @{ hybrid = 'Smooth senza Explorer'; explore = 'Explorer con Smooth'; explorer = 'Explorer' }
  "Shell: $($names[$now]) ($now)$(if ($Mode -ne 'status') { '. Vale dal prossimo accesso.' })"
  if ($SignOut -and $Mode -ne 'status') { & "$env:WINDIR\System32\logoff.exe" }
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
