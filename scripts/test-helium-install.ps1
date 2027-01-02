# CachyWin - prova di installazione su un Windows usa e getta (runner GitHub o VM), da amministratore: scrive in HKLM e in Program Files.
#   -Part shell      associazioni, collegamento Start, cosa resta dopo un aggiornamento di Helium
#   -Part channel    aggiornamento, canale cachy, ripiego sull'ufficiale, file alterato, ritorno indietro
#   -Part forcelist  estensione imposta con ExtensionInstallForcelist da un server nostro: Chromium la rifiuta fuori da dominio e MDM
param([Parameter(Mandatory)][ValidateSet('shell', 'channel', 'forcelist')][string]$Part, [Parameter(Mandatory)][string]$Payload)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
if (-not $env:GITHUB_ACTIONS -and -not $env:CACHYWIN_THROWAWAY) { throw 'solo su una macchina usa e getta (CACHYWIN_THROWAWAY=1)' }
$script:bad = 0
function Check($ok, $what) { if ($ok) { "OK   $what" } else { "FAIL $what"; $script:bad++ } }
$cw = 'C:\Program Files\CachyWin'; $null = New-Item -ItemType Directory -Force $cw
Copy-Item "$Payload\*" $cw -Recurse -Force
$hs = "$cw\CachyWin-Helium.ps1"; $app = "$env:LOCALAPPDATA\imput\Helium\Application"; $test = "$PSScriptRoot\test-helium.mjs"
$lnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Helium.lnk'
function Run-Helium { $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $hs @args; Write-Host "     $args -> $o"; "$o" }
function Get-Link { $s = New-Object -ComObject Shell.Application; $i = $s.Namespace((Split-Path $lnk)).ParseName('Helium.lnk')
  [pscustomobject]@{ target = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath; aumid = $i.ExtendedProperty('System.AppUserModel.ID') } }
function Stop-Helium { Get-Process chrome -EA SilentlyContinue | Where-Object { "$($_.Path)" -like "$app\*" } | Stop-Process -Force; Start-Sleep 2 }
function Get-FirstCmd { for ($i = 0; $i -lt 40; $i++) { $c = Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -notmatch '--type=' -and "$($_.ExecutablePath)" -like "$app\*" } | Select-Object -First 1; if ($c) { return $c.CommandLine }; Start-Sleep -Milliseconds 500 }; '' }
function New-Catalog($o, $c) { $f = "$env:TEMP\cat-$([guid]::NewGuid().ToString('N')).json"; @{ official = $o; cachy = $c } | ConvertTo-Json -Depth 4 | Set-Content $f -Encoding UTF8; $f }
$real = (Get-Content "$cw\appconfig\helium-channel.json" -Raw | ConvertFrom-Json).official
$null = Run-Helium -Update
Check (Test-Path "$app\$($real.version)\chrome.dll") "Helium $($real.version) installato dal catalogo"

if ($Part -eq 'shell') {
  $before = Get-Link
  Check ($before.aumid -like 'Helium*') "collegamento Start di Helium ($($before.aumid)) -> $($before.target)"
  @"
<?xml version="1.0" encoding="UTF-8"?>
<DefaultAssociations>
  <Association Identifier="http" ProgId="HeliumHTM.X" ApplicationName="Helium" />
  <Association Identifier="https" ProgId="HeliumHTM.X" ApplicationName="Helium" />
  <Association Identifier=".html" ProgId="HeliumHTM.X" ApplicationName="Helium" />
</DefaultAssociations>
"@ | Set-Content C:\Windows\System32\HeliumDefaultAssoc.xml -Encoding UTF8
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$cw\CachyWin-FileAssoc.ps1" | Out-Null
  $fa = Get-Content C:\ProgramData\CachyWin\fileassoc-last.json -Raw | ConvertFrom-Json
  "     web=$($fa.web) userDefaults=$($fa.userDefaults) note=$($fa.notes -join ' | ')"
  Check ((Get-Content C:\ProgramData\CachyWin\DefaultAssoc.xml -Raw) -match 'Identifier="https" ProgId="CachyWin.Helium"') 'https -> CachyWin.Helium nel file delle associazioni'
  $l = Get-Link
  Check ($l.target -eq "$cw\cachywin-helium.exe" -and $l.aumid -eq $before.aumid) "collegamento Start -> launcher, stesso AppUserModelID ($($l.aumid))"

  if (Test-Path "$cw\CachyWin-Smooth.ps1") {
    $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$cw\CachyWin-Smooth.ps1" -Pins
    $pin = "$(Get-Content "$env:LOCALAPPDATA\Smooth\config.toml" | Where-Object { $_ -match '^pins' })"; "     $pin"
    Check ($pin.Contains("'$($l.aumid)'") -and $pin -notmatch 'chrome\.exe') 'pin di Smooth = AppUserModelID di Helium'
  }

  foreach ($how in @(@('link https', { Start-Process 'https://example.com/?a=1&b=2' }), @('collegamento Start (AppsFolder)', { Start-Process "shell:AppsFolder\$($l.aumid)" }), @('App Paths (Alt+B)', { Start-Process 'cachywin-helium' }))) {
    Stop-Helium; & $how[1]; $c = Get-FirstCmd; "     $c"
    Check ($c -match 'BackForwardCacheSize:cache_size/1' -and $c -match 'helium-tab-sleeper') "$($how[0]): Helium parte con i flag"
    if ($how[0] -eq 'link https') { Check ($c -match '--single-argument https://example\.com/\?a=1&b=2') 'indirizzo intero' }
  }
  Stop-Helium
  # un aggiornamento di Helium = il suo installer sopra la versione presente
  $f = Get-ChildItem "$env:LOCALAPPDATA\CachyWin\helium\installers" | Select-Object -First 1
  (Start-Process $f.FullName -ArgumentList '--do-not-launch-chrome' -PassThru).WaitForExit(180000) | Out-Null
  $l2 = Get-Link
  Check ((Get-ItemProperty 'HKLM:\SOFTWARE\Classes\CachyWin.Helium\shell\open\command').'(default)' -match 'cachywin-helium') 'dopo l''installer di Helium: il nostro ProgID resta'
  "     dopo l'installer il collegamento Start punta a $($l2.target)"
  # v49: basta il controllo che gira a ogni accesso, senza amministratore
  (Start-Process "$cw\cachywin-helium.exe" '--cachywin-repair' -PassThru).WaitForExit(); for ($i = 0; $i -lt 20 -and (Get-Link).target -ne "$cw\cachywin-helium.exe"; $i++) { Start-Sleep 1 }
  $l4 = Get-Link; Check ($l4.target -eq "$cw\cachywin-helium.exe" -and $l4.aumid -eq $before.aumid) 'il controllo all''accesso rimette il collegamento da solo'
  Check ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run').CachyWinHelium -like '*--cachywin-repair') 'controllo registrato a ogni accesso'
  $null = Run-Helium -Setup; $l3 = Get-Link
  Check ($l3.target -eq "$cw\cachywin-helium.exe" -and $l3.aumid -eq $before.aumid) 'il controllo settimanale rimette il collegamento'
}
elseif ($Part -eq 'channel') {
  Check ((Run-Helium -Update) -match 'gia'' aggiornato') 'secondo aggiornamento: niente da fare'
  $c = $real.PSObject.Copy(); $c | Add-Member rev 1
  Check ((Run-Helium -Channel cachy -Update) -match 'gia'' aggiornato') 'canale cachy senza build nostra: resta l''ufficiale'
  Check ((Run-Helium -Update -Catalog (New-Catalog $real $c)) -match 'cachy\.1 installato') 'canale cachy: installata la revisione 1 (stesso installer, solo per la prova)'
  $p = "$(& "$cw\cachywin-helium.exe" --cachywin-print | Out-String)"; Check ($p -and $p -notmatch 'enable-features') "build custom: il launcher non aggiunge flag"
  $new = $real.PSObject.Copy(); $new.version = '0.23.99.1'; $new.sha256 = '0' * 64
  Check ((Run-Helium -Update -Catalog (New-Catalog $new $c)) -match 'ERRORE') 'ufficiale piu'' recente della nostra: vince, e con SHA-256 sbagliato si ferma'
  Check ((Run-Helium -Status) -match 'cachy\.1') 'dopo l''errore resta la versione di prima'
  Check ((Run-Helium -Channel official -Update) -match 'canale official') 'ritorno al canale ufficiale'
  $p = "$(& "$cw\cachywin-helium.exe" --cachywin-print | Out-String)"; Check ($p -match 'BackForwardCacheSize') 'build ufficiale: flag di nuovo presenti'
  # ritorno a una versione piu' vecchia: si parte da 0.23.1.1
  Get-ChildItem $app -Directory | Where-Object Name -match '^\d' | Select-Object -First 1 | ForEach-Object { (Start-Process "$($_.FullName)\Installer\setup.exe" '--uninstall --force-uninstall' -PassThru).WaitForExit(120000) | Out-Null }
  Remove-Item "$env:LOCALAPPDATA\CachyWin\helium" -Recurse -Force
  $r = (Invoke-RestMethod 'https://api.github.com/repos/imputnet/helium-windows/releases/tags/0.23.1.1' -Headers @{ Authorization = "Bearer $env:GH_TOKEN" }).assets | Where-Object name -eq 'helium_0.23.1.1_x64-mini-installer.exe'
  $o = @{ version = '0.23.1.1'; url = $r.browser_download_url; size = $r.size; sha256 = ($r.digest -replace '^sha256:') }
  Check ((Run-Helium -Update -Catalog (New-Catalog $o $null)) -match '0\.23\.1\.1 installato') 'installata 0.23.1.1'
  $mark = "$env:LOCALAPPDATA\imput\Helium\User Data\prova.txt"; $null = New-Item (Split-Path $mark) -ItemType Directory -Force; 'x' | Set-Content $mark
  Check ((Run-Helium -Update) -match "$($real.version) installato") 'aggiornata alla versione del catalogo'
  Check ((Run-Helium -Rollback) -match '0\.23\.1\.1 rimesso') 'ritorno indietro'
  Check ((Test-Path "$app\0.23.1.1\chrome.dll") -and -not (Test-Path "$app\$($real.version)") -and (Test-Path $mark)) 'versione vecchia presente, profilo intatto'
}
else {
  $w = "$env:TEMP\fl"; $null = New-Item -ItemType Directory -Force $w; Copy-Item "$cw\appconfig\helium-tab-sleeper" "$w\s" -Recurse
  $null = (Start-Process "$app\chrome.exe" -ArgumentList "--pack-extension=$w\s", "--user-data-dir=$w\p", '--no-message-box' -PassThru).WaitForExit(30000)
  $id = node -e "const c=require('crypto'),k=c.createPublicKey(c.createPrivateKey(require('fs').readFileSync(process.argv[1]))).export({type:'spki',format:'der'});console.log([...c.createHash('sha256').update(k).digest('hex').slice(0,32)].map(x=>String.fromCharCode(97+parseInt(x,16))).join(''))" "$w\s.pem"
  Check ((Test-Path "$w\s.crx") -and $id.Length -eq 32) "CRX creato, id $id"
  "<?xml version='1.0' encoding='UTF-8'?><gupdate xmlns='http://www.google.com/update2/response' protocol='2.0'><app appid='$id'><updatecheck codebase='http://127.0.0.1:8099/s.crx' version='1.0.0'/></app></gupdate>" | Set-Content "$w\update.xml" -Encoding ASCII
  $srv = Start-Process node -ArgumentList '-e', "`"require('http').createServer((q,r)=>{const f=q.url.split('?')[0];console.log(f);r.setHeader('content-type',f.endsWith('crx')?'application/x-chrome-extension':'text/xml');r.end(require('fs').readFileSync('$($w -replace '\\','/')'+f))}).listen(8099)`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$w\srv.log"
  Start-Sleep 2; Check ((Invoke-WebRequest 'http://127.0.0.1:8099/update.xml?prova' -UseBasicParsing).StatusCode -eq 200) 'il server delle estensioni risponde'
  $k = 'HKLM:\SOFTWARE\Policies\Helium\ExtensionInstallForcelist'; $null = New-Item $k -Force; Set-ItemProperty $k 1 "$id;http://127.0.0.1:8099/update.xml"
  & node $test --exe "$app\chrome.exe" --mode ext --bf 0; Check ($LASTEXITCODE -eq 0) 'ExtensionInstallForcelist da un server nostro: estensione rifiutata'
  "     richieste al server (la prima e' la nostra prova): $((Get-Content "$w\srv.log" -EA SilentlyContinue) -join ' ')"
  Remove-Item $k -Recurse -Force
  & node $test --exe "$cw\cachywin-helium.exe" --mode ext --bf 1; Check ($LASTEXITCODE -eq 0) 'cachywin-helium.exe (--load-extension): estensione attiva'
  $srv | Stop-Process -Force
}
if ($script:bad) { "$script:bad prove fallite"; exit 1 }
'INSTALL_TEST_OK'
