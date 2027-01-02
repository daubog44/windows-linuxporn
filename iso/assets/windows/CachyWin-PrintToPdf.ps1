# CachyWin v49 - "Microsoft Print to PDF" (PrintService evento 359, errore 587). Vedi docs/PRINT_TO_PDF.md
# Nell'immagine Microsoft 26100.1742 il catalogo prnms009.cat e' della build 1591, ma prnms009.inf ha ancora DriverVer 10.0.26100.1:
# lo spooler rifiuta il pacchetto (0xE000024B, hash non nel catalogo) e riprova a ogni avvio. Qui si ricostruisce in una cartella
# temporanea l'INF che il catalogo FIRMATO da Microsoft si aspetta e lo si installa con pnputil, che ricontrolla la firma.
# WinSxS e System32\spool\tools non vengono toccati. Nessun riavvio.
#   -Setup  installa se Windows ha ancora l'installazione in sospeso (chiave OfflinePrinters); se l'utente ha tolto la stampante non la rimette
#   -Status stampa lo stato senza cambiare nulla
param([switch]$Setup, [switch]$Status)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$driver = 'Microsoft Print To PDF'
$printer = 'Microsoft Print to PDF'
$src = Join-Path $env:windir "System32\spool\tools\$driver"
$pending = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\OfflinePrinters\$driver"
$files = 'prnms009.cat', 'prnms009.inf', 'MPDW-PDC.xml', 'MPDW-pipelineconfig.xml', 'MPDW-manifest.ini', 'MPDW-constraints.js', 'MPDW_devmode_map.xml'

function Get-PdfPrinter { Get-Printer -Name $printer -ErrorAction SilentlyContinue }
# Il catalogo elenca gli SHA-1 dei file: basta cercarne i byte. La firma del catalogo la verifica pnputil.
function Test-InCatalog([byte[]]$Data, [string]$CatHex) {
  $sha = [Security.Cryptography.SHA1]::Create()
  try { $CatHex.Contains([BitConverter]::ToString($sha.ComputeHash($Data))) } finally { $sha.Dispose() }
}
function Get-State {
  if (Get-PdfPrinter) { return 'ok' }
  if (-not (Test-Path -LiteralPath (Join-Path $src 'prnms009.inf'))) { return 'off (funzionalita'' Windows disattivata)' }
  if (-not (Test-Path -LiteralPath $pending)) { return 'removed (tolta dall''utente)' }
  'pending'
}

if (-not $Setup) { Get-State; exit 0 }

$work = $null
try {
  $svc = Get-Service Spooler
  if ($svc.StartType -eq 'Disabled') { 'skip (Spooler disattivato)'; exit 0 }
  if ($svc.Status -ne 'Running') { Start-Service Spooler; $svc.WaitForStatus('Running', '00:00:30') }
  $state = Get-State
  if ($state -ne 'pending') {
    # Stampante presente ma tentativo ancora in sospeso: lo spooler lo ripeterebbe a ogni avvio
    if ($state -eq 'ok' -and (Test-Path -LiteralPath $pending)) { Remove-Item -LiteralPath $pending -Recurse -Force }
    $state; exit 0
  }

  $catHex = [BitConverter]::ToString([IO.File]::ReadAllBytes((Join-Path $src 'prnms009.cat')))
  $inf = [IO.File]::ReadAllBytes((Join-Path $src 'prnms009.inf'))
  $note = 'INF originale'
  if (-not (Test-InCatalog $inf $catHex)) {
    $uni = [Text.Encoding]::Unicode
    $fixed = $null
    # La versione giusta e' quella del componente WinSxS a cui il catalogo e' collegato
    $builds = Get-ChildItem (Join-Path $env:windir 'WinSxS') -Directory -Filter 'amd64_microsoft-windows-printing-printtopdf_*' |
      ForEach-Object { if ($_.Name -match '_(10\.0\.\d+\.\d+)_') { $Matches[1] } } | Select-Object -Unique
    foreach ($b in $builds) {
      $text = $uni.GetString($inf) -replace '(?m)^(DriverVer\s*=\s*[\d/]+,)[\d.]+', ('${1}' + $b)
      $try = $uni.GetBytes($text)
      if (Test-InCatalog $try $catHex) { $fixed = $try; $note = "DriverVer $b"; break }
    }
    if (-not $fixed) { throw 'prnms009.inf non corrisponde al catalogo e nessuna versione nota lo corregge' }
    $inf = $fixed
  }

  $work = Join-Path $env:windir ('Temp\cachywin-pdf-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $work | Out-Null
  foreach ($f in $files) { Copy-Item -LiteralPath (Join-Path $src $f) -Destination $work }
  [IO.File]::WriteAllBytes((Join-Path $work 'prnms009.inf'), $inf)
  $out = & "$env:windir\System32\pnputil.exe" /add-driver (Join-Path $work 'prnms009.inf')
  if ($LASTEXITCODE -notin 0, 259, 3010) { throw "pnputil rc=$LASTEXITCODE $($out | Select-Object -Last 2)" }

  if (-not (Get-PrinterDriver -Name $driver -ErrorAction SilentlyContinue)) { Add-PrinterDriver -Name $driver }
  if (-not (Get-PrinterPort -Name 'PORTPROMPT:' -ErrorAction SilentlyContinue)) { throw 'porta PORTPROMPT: assente' }
  Add-Printer -Name $printer -DriverName $driver -PortName 'PORTPROMPT:'
  if (-not (Get-PdfPrinter)) { throw 'stampante non creata' }
  if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending -Recurse -Force }
  "fixed ($note)"
  exit 0
} catch {
  "error ($($_.Exception.Message))"
  exit 1
} finally {
  if ($work -and (Test-Path -LiteralPath $work)) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
