# CachyWin v49 - Helium: avvio con i flag per la memoria, canale degli aggiornamenti, ritorno indietro (docs/BROWSER.md, docs/HELIUM_BUILD.md)
#   -Status                    versione installata, canale, cosa propone il catalogo
#   -Setup                     (amministratore) ProgID, voce in App predefinite, collegamenti Start -> cachywin-helium.exe.
#                              Lo chiama CachyWin-FileAssoc.ps1 al primo accesso e ogni settimana: gli aggiornamenti di Helium riscrivono
#                              le proprie associazioni e il collegamento Start, non le nostre.
#   -Links                     (senza amministratore) solo l'utente corrente: collegamento Start e App Paths. Lo lancia cachywin-helium.exe, a ogni
#                              accesso e a ogni avvio, quando trova il collegamento riscritto da un aggiornamento ufficiale
#   -Channel official|cachy    official (predefinito): build di Helium, si aggiorna da sola. cachy: build CachyWin, la aggiorna solo questo script
#   -Update                    installa la versione del canale, se serve. Se la build CachyWin non c'e' o e' piu' vecchia, mette l'ufficiale
#   -Rollback                  rimette la versione precedente installata da qui (e il profilo, se era cambiata la major di Chromium)
# -Channel, -Update e -Rollback valgono per l'utente che li lancia, senza amministratore. Catalogo: appconfig\helium-channel.json, che arriva
# solo dall'updater firmato di Orbit (Ed25519 + SHA-256); qui si controllano dimensione e SHA-256 dell'installer.
param([switch]$Status, [switch]$Setup, [switch]$Links, [ValidateSet('official', 'cachy')][string]$Channel, [switch]$Update, [switch]$Rollback,
  [string]$Catalog = (Join-Path $PSScriptRoot 'appconfig\helium-channel.json'))
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$launcher = Join-Path $PSScriptRoot 'cachywin-helium.exe'
$base = Join-Path $env:LOCALAPPDATA 'imput\Helium'
$app = Join-Path $base 'Application'
$mine = Join-Path $env:LOCALAPPDATA 'CachyWin\helium'
$stateFile = Join-Path $mine 'state.json'

function Get-Installed([string]$dir = $app) {
  $v = Get-ChildItem $dir -Directory -EA SilentlyContinue | Where-Object { $_.Name -match '^\d+(\.\d+){3}$' -and (Test-Path "$($_.FullName)\chrome.dll") } |
    Sort-Object { [version]$_.Name } | Select-Object -Last 1
  if (-not $v -or -not (Test-Path "$dir\chrome.exe")) { return $null }
  $rev = 0; $m = Join-Path $v.FullName 'cachywin.json'
  if (Test-Path $m) { $rev = [int](Get-Content $m -Raw | ConvertFrom-Json).rev }
  [pscustomobject]@{ version = [version]$v.Name; rev = $rev; dir = $v.FullName }
}
function Get-Label($v, $rev) { if ($rev) { "$v-cachy.$rev" } else { "$v" } }
function Get-State {
  $s = if (Test-Path $stateFile) { Get-Content $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json }
  [ordered]@{ channel = $(if ($s.channel -eq 'cachy') { 'cachy' } else { 'official' }); current = $s.current; previous = $s.previous; profile = $s.profile }
}
function Save-State($s) { $null = New-Item -ItemType Directory -Force $mine; $s | ConvertTo-Json -Depth 4 | Set-Content $stateFile -Encoding UTF8 }

# Cosa installare: mai la build CachyWin se l'ufficiale e' piu' recente (una correzione di sicurezza non aspetta una patch)
function Select-Package($cat, [string]$channel) {
  if ($channel -eq 'cachy' -and $cat.cachy -and [version]$cat.cachy.version -ge [version]$cat.official.version) { return $cat.cachy }
  $cat.official
}
function Test-Needed($now, $pkg) {
  if (-not $now) { return $true }
  $v = [version]$pkg.version; $rev = [int]$pkg.rev
  if ($v -ne $now.version) { return $v -gt $now.version }
  # stessa versione: revisione nuova, oppure cambio di canale
  $rev -gt $now.rev -or ($now.rev -and -not $rev)
}

# Il collegamento Start tiene l'AppUserModelID di Helium: Smooth e la barra raggruppano le finestre con il pin
function Set-StartLink([string]$programs, [string]$exe) {
  $f = Join-Path $programs 'Helium.lnk'
  if (-not (Test-Path $f) -or -not (Test-Path $launcher)) { return $false }
  $l = (New-Object -ComObject WScript.Shell).CreateShortcut($f)
  if ($l.TargetPath -ne $launcher) { $l.TargetPath = $launcher; $l.IconLocation = "$exe,0"; $l.Save() }
  $true
}
# L'installer di Helium registra chrome.exe in App Paths dell'utente (Win+R, "start chrome"): anche quello passa dal launcher.
# Solo se punta a Helium: un Chrome vero resta com'e'
function Set-UserAppPath([string]$hive) {
  $k = "Registry::$hive\Software\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe"
  if ("$((Get-ItemProperty -LiteralPath $k -EA SilentlyContinue).'(default)')" -like '*\imput\Helium\Application\chrome.exe*') { Set-ItemProperty -LiteralPath $k -Name '(default)' -Value $launcher }
}
function Invoke-Links {
  if (-not (Test-Path $launcher)) { throw 'manca cachywin-helium.exe (Orbit, Aggiornamenti, Ripara)' }
  if (-not (Test-Path "$app\chrome.exe")) { throw 'Helium non e'' installato per questo utente' }
  $ok = Set-StartLink ([Environment]::GetFolderPath('Programs')) "$app\chrome.exe"
  Set-UserAppPath 'HKEY_CURRENT_USER'
  "Helium: collegamento Start $(if ($ok) { 'a posto' } else { 'assente' })"
}
function Invoke-Setup {
  if (-not (Test-Path $launcher)) { throw 'manca cachywin-helium.exe (Orbit, Aggiornamenti, Ripara)' }
  $links = 0; $users = 0; $icon = ''
  foreach ($u in Get-ChildItem 'C:\Users' -Directory -EA SilentlyContinue) {
    $exe = Join-Path $u.FullName 'AppData\Local\imput\Helium\Application\chrome.exe'
    if (-not (Test-Path $exe)) { continue }
    $users++; $icon = '%LOCALAPPDATA%\imput\Helium\Application\chrome.exe,0'
    if (Set-StartLink (Join-Path $u.FullName 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs') $exe) { $links++ }
  }
  if (-not $users) { throw 'Helium non e'' installato per nessun utente' }
  $c = 'HKLM:\SOFTWARE\Classes\CachyWin.Helium'
  $null = New-Item "$c\shell\open\command" -Force; $null = New-Item "$c\DefaultIcon" -Force
  Set-ItemProperty $c '(default)' 'Helium'; Set-ItemProperty $c 'URL Protocol' ''
  # come l'associazione di Helium: con --single-argument l'indirizzo resta un solo argomento, qualunque cosa contenga
  Set-ItemProperty "$c\shell\open\command" '(default)' "`"$launcher`" --single-argument %1"
  $null = New-ItemProperty "$c\DefaultIcon" -Name '(default)' -Value $icon -PropertyType ExpandString -Force
  $k = 'HKLM:\SOFTWARE\CachyWin\Helium\Capabilities'
  $null = New-Item "$k\URLAssociations" -Force; $null = New-Item "$k\FileAssociations" -Force
  Set-ItemProperty $k ApplicationName 'Helium (CachyWin)'; Set-ItemProperty $k ApplicationDescription 'Helium con i flag di CachyWin per la memoria'
  foreach ($p in 'http', 'https') { Set-ItemProperty "$k\URLAssociations" $p 'CachyWin.Helium' }
  foreach ($e in '.htm', '.html', '.shtml', '.xht', '.xhtml', '.webp', '.svg', '.pdf') { Set-ItemProperty "$k\FileAssociations" $e 'CachyWin.Helium' }
  $ra = 'HKLM:\SOFTWARE\RegisteredApplications'; if (-not (Test-Path $ra)) { $null = New-Item $ra -Force }
  Set-ItemProperty $ra 'CachyWin.Helium' 'SOFTWARE\CachyWin\Helium\Capabilities'
  $ap = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\cachywin-helium.exe'   # Alt+B di GlazeWM, Win+R
  $null = New-Item $ap -Force; Set-ItemProperty $ap '(default)' $launcher
  foreach ($h in Get-ChildItem Registry::HKEY_USERS -EA SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' }) { Set-UserAppPath $h.Name }
  # A ogni accesso: Helium si aggiorna da solo ogni pochi giorni e rimette il suo collegamento. Il controllo legge un file e finisce
  $run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
  if (-not (Test-Path $run)) { $null = New-Item $run -Force }
  Set-ItemProperty $run 'CachyWinHelium' "`"$launcher`" --cachywin-repair"
  "Helium: avvio con i flag di CachyWin, $links collegamenti Start su $users utenti"
}

function Assert-Closed {
  $open = @(Get-Process chrome -EA SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith("$app\", 'OrdinalIgnoreCase') })
  if ($open) { throw 'Helium e'' aperto: chiuderlo e riprovare' }
}
function Copy-Tree([string]$from, [string]$to, [string[]]$skip) {
  $x = @($from, $to, '/E', '/COPY:DAT', '/XJ', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP'); if ($skip) { $x += '/XD'; $x += $skip }
  $null = & robocopy.exe @x; if ($LASTEXITCODE -ge 8) { throw "copia del profilo non riuscita (robocopy $LASTEXITCODE)" }
}
function Install-Package($pkg, [string]$file) {
  $h = (Get-FileHash $file -Algorithm SHA256).Hash
  if ((Get-Item $file).Length -ne $pkg.size -or $h -ne $pkg.sha256) { Remove-Item $file -Force; throw "SHA-256 o dimensione diversi dal catalogo ($h): non installato" }
  $p = Start-Process $file -ArgumentList '--do-not-launch-chrome' -PassThru -WindowStyle Hidden
  if (-not $p.WaitForExit(300000)) { throw 'l''installer di Helium non finisce' }
  $now = Get-Installed
  if (-not $now -or $now.version -ne [version]$pkg.version) { throw "installer terminato (codice $($p.ExitCode)) ma la versione presente e' $($now.version)" }
  $m = Join-Path $now.dir 'cachywin.json'
  if ($pkg.rev) { @{ rev = [int]$pkg.rev; sha256 = $pkg.sha256 } | ConvertTo-Json | Set-Content $m -Encoding ASCII } else { Remove-Item $m -Force -EA SilentlyContinue }
  $prefs = Join-Path $PSScriptRoot 'appconfig\helium-initial_preferences.json'
  if ((Test-Path $prefs) -and -not (Test-Path "$app\initial_preferences")) { Copy-Item $prefs "$app\initial_preferences" }
  $null = Set-StartLink ([Environment]::GetFolderPath('Programs')) "$app\chrome.exe"
}
function Get-Record($pkg) { [ordered]@{ version = "$($pkg.version)"; rev = [int]$pkg.rev; sha256 = $pkg.sha256; size = $pkg.size; file = "$(Get-Label $pkg.version $pkg.rev).exe" } }

function Invoke-Update {
  $cat = Get-Content $Catalog -Raw -Encoding UTF8 | ConvertFrom-Json
  $s = Get-State; $now = Get-Installed; $pkg = Select-Package $cat $s.channel
  if (-not (Test-Needed $now $pkg)) { return "Helium $(Get-Label $now.version $now.rev): gia' aggiornato (canale $($s.channel))" }
  Assert-Closed
  $rec = Get-Record $pkg; $dir = Join-Path $mine 'installers'; $null = New-Item -ItemType Directory -Force $dir
  $file = Join-Path $dir $rec.file
  if (-not (Test-Path $file) -or (Get-FileHash $file).Hash -ne $pkg.sha256) {
    & "$env:WINDIR\System32\curl.exe" -q -fsSL --proto '=https' --retry 3 --connect-timeout 15 --speed-limit 1000 --speed-time 60 -o $file -- $pkg.url
    if ($LASTEXITCODE -ne 0) { throw "download non riuscito (curl $LASTEXITCODE)" }
  }
  # Il secondo numero di Helium segue la major di Chromium: un profilo aperto da una major nuova puo' non tornare indietro
  if ($now -and $now.version.Minor -ne ([version]$pkg.version).Minor -and (Test-Path "$base\User Data")) {
    $bak = Join-Path $mine 'profile'; if (Test-Path $bak) { Remove-Item $bak -Recurse -Force }
    Copy-Tree "$base\User Data" $bak @('Cache', 'Code Cache', 'GPUCache', 'GrShaderCache', 'ShaderCache', 'DawnGraphiteCache', 'DawnWebGPUCache', 'CacheStorage', 'Crashpad')
    $s.profile = "$($now.version)"
  }
  Install-Package $pkg $file
  # il precedente e' quello che c'era davvero: se Helium si e' aggiornato da solo non ne abbiamo l'installer
  $s.previous = if ($now -and $s.current -and $s.current.version -eq "$($now.version)" -and [int]$s.current.rev -eq $now.rev) { $s.current } else { $null }
  $s.current = $rec; Save-State $s
  $keep = @($rec.file, $s.previous.file); Get-ChildItem $dir -File | Where-Object Name -notin $keep | Remove-Item -Force
  "Helium $(Get-Label $pkg.version $pkg.rev) installato (canale $($s.channel))"
}
function Invoke-Rollback {
  $s = Get-State; $prev = $s.previous; $now = Get-Installed
  if (-not $prev) { throw 'nessuna versione precedente installata da qui' }
  $file = Join-Path $mine "installers\$($prev.file)"; if (-not (Test-Path $file)) { throw "manca $file" }
  if ((Get-FileHash $file).Hash -ne $prev.sha256) { throw "$file e' alterato" }
  Assert-Closed
  if ($now -and $now.version -gt [version]$prev.version) {
    # l'installer rifiuta una versione piu' vecchia: prima si disinstalla (il profilo resta)
    $p = Start-Process (Join-Path $now.dir 'Installer\setup.exe') -ArgumentList '--uninstall', '--force-uninstall' -PassThru -WindowStyle Hidden
    if (-not $p.WaitForExit(120000)) { throw 'la disinstallazione non finisce' }
    if (Get-Installed) { throw "disinstallazione non riuscita (codice $($p.ExitCode))" }
  }
  Install-Package $prev $file
  $bak = Join-Path $mine 'profile'; $note = ''
  if ($now.version.Minor -ne ([version]$prev.version).Minor -and $s.profile -eq $prev.version -and (Test-Path $bak)) {
    $old = "$base\User Data.$($now.version)"; if (Test-Path $old) { throw "esiste gia' $old" }
    if (Test-Path "$base\User Data") { Rename-Item "$base\User Data" $old }
    Copy-Tree $bak "$base\User Data" @(); $note = "; profilo di prima dell'aggiornamento rimesso, quello attuale e' in $old"
  }
  $s.current = $prev; $s.previous = $null; Save-State $s
  "Helium $(Get-Label $prev.version $prev.rev) rimesso$note"
}

try {
  if ($Setup) { Invoke-Setup }
  if ($Links) { Invoke-Links }
  if ($Channel) { $s = Get-State; $s.channel = $Channel; Save-State $s; "Canale di Helium: $Channel" }
  if ($Update) { Invoke-Update }
  if ($Rollback) { Invoke-Rollback }
  if ($Status -or -not ($Setup -or $Links -or $Channel -or $Update -or $Rollback)) {
    $now = Get-Installed; $s = Get-State; $cat = if (Test-Path $Catalog) { Get-Content $Catalog -Raw -Encoding UTF8 | ConvertFrom-Json }
    $pkg = if ($cat) { Select-Package $cat $s.channel }
    [ordered]@{ installed = $(if ($now) { Get-Label $now.version $now.rev } else { '' }); channel = $s.channel
      available = $(if ($pkg) { Get-Label $pkg.version $pkg.rev } else { '' }); needed = [bool]($pkg -and (Test-Needed $now $pkg)); previous = "$($s.previous.file)" } | ConvertTo-Json
  }
  exit 0
} catch { "ERRORE: $($_.Exception.Message)"; exit 1 }
