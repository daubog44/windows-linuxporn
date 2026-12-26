# CachyWin Golden Image - eseguito DENTRO la VM golden (Audit Mode, dopo convergenza).
# Flusso: gate --verify (BLOCCANTE) -> pulizia artefatti -> azzeramento stato/drift/log
#         -> marcatore golden -> gestione Appx/WSL per-utente -> rimozione account di deploy
#         (DevUser/defaultuser0, altrimenti OOBE del deploy va in hang)
#         -> sysprep /generalize /oobe /mode:vm /shutdown (DEFAULT "VM-optimized", roadmap punto 2 Opzione B;
#            override con -SysprepArgs / env CACHYWIN_SYSPREP_ARGS).
# Al prossimo boot l'unattend/$OEM$ della ISO golden riprende il controllo; V36-AutoSetup, trovando
# il marcatore golden-image.json, salta la ri-applicazione del playbook ReviOS (gia' nel WIM).
param(
  [switch]$Force,                       # salta il gate --verify (solo per diagnosi)
  [string]$Commit = $env:CACHYWIN_COMMIT, # commit sorgente, inciso nel marcatore golden
  # Argomenti di sysprep. DEFAULT = golden "VM-optimized" (roadmap punto 2, Opzione B):
  #   /generalize /oobe /mode:vm /shutdown /quiet
  # `/mode:vm` resetta il SID ma SALTA la ri-rilevazione hardware al deploy (incluso il reseal
  # delle varianti kernel CPU-specifiche, es. LA57, che su component store debloatato ReviOS
  # fallisce con c0000428/STATUS_INVALID_IMAGE_HASH e manda l'OOBE in "Why did my PC restart?").
  # Vincolo Microsoft: con /mode:vm l'immagine e' garantita solo su VM con lo stesso profilo HW
  # virtuale -> la ISO golden e' una VARIANTE OPZIONALE per VM; la ISO normale (full generalize)
  # resta il default universale/real-PC. Vedi docs/GOLDEN_OOBE_DIAGNOSIS.md e docs/ROADMAP.md.
  # Override possibile (es. diagnosi): '/generalize /oobe /shutdown /quiet' (full-HW, non-VM) o
  # '/oobe /shutdown /quiet' (senza generalize: non resetta il SID).
  [string]$SysprepArgs = $(if ($env:CACHYWIN_SYSPREP_ARGS) { $env:CACHYWIN_SYSPREP_ARGS } else { '/generalize /oobe /mode:vm /shutdown /quiet' })
)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\CachyWin'
function W($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" }
W '=== CachyWin golden capture: preparazione sysprep ==='

# --- [1] Gate --verify BLOCCANTE --------------------------------------------
# In Audit Mode gira come Administrator built-in: i check HKCU/profilo-utente falliscono per
# design (le personalizzazioni sono su DevUser/Default, non su Administrator). Usiamo
# --ignore-user: il verifier esclude quei check dal codice di uscita, bloccando solo su FAIL reali.
$verify = 'C:\Program Files\CachyWin\orbit.exe'
if (-not (Test-Path $verify)) { W "ERRORE: verifier assente ($verify): immagine non convergente"; if (-not $Force) { exit 2 } }
if ((Test-Path $verify) -and -not $Force) {
  $vout = Join-Path $env:TEMP 'golden-verify.txt'
  & $verify --verify --ignore-user --out $vout | Out-Null
  $code = $LASTEXITCODE
  if (Test-Path $vout) { Get-Content $vout | Select-Object -First 2 | ForEach-Object { W "  verify> $_" } }
  if ($code -ne 0) {
    W "GATE FALLITO: --verify --ignore-user ha FAIL reali (exit=$code). Sysprep ANNULLATO."
    W "Correggere la convergenza e rilanciare (oppure -Force per forzare, sconsigliato)."
    exit 1
  }
  W "  GATE OK: --verify --ignore-user FAIL=0 (check HKCU esclusi per design)."
}

# --- [1b] Check reboot/servicing pendente (BLOCCANTE) ------------------------
# DUE rischi distinti:
#  1) sysprep /generalize rifiuta con 0x8007139f ("one or more Windows updates require a reboot",
#     gle=0x36b7) se restano operazioni di servicing/WU in sospeso.
#  2) ANCHE QUANDO sysprep riesce, un'immagine generalizzata catturata con una SESSIONE CBS
#     PENDENTE (es. rimozioni FoD del debloat ReviOS completate hr=0x0 ma con "reboot count: 1"
#     non assestato) finisce nel WIM con RebootPending/SessionsPending. Al DEPLOY l'OOBE prova a
#     finalizzare quel servicing offline, non ci riesce, marca l'immagine IMAGE_STATE_UNDEPLOYABLE
#     e mostra la schermata "Why did my PC restart?" (richiede rete/aggiornamento): la convergenza
#     non parte mai (nessun logon DevUser, LicenseStatus resta 5, golden-state.json assente).
# Per questo il gate copre TUTTE le forme di pending (CBS SessionsPending/RebootInProgress/
# PackagesPending, CBS RebootPending, WU RebootRequired, PendingFileRenameOperations) e abortisce:
# il flusso deve assestare il component store con un reboot PRIMA del sysprep (release.sh esegue la
# fase "settle" reboot-until-clean; per esecuzioni manuali riavviare la VM e rilanciare la cattura).
if (-not $Force) {
  $cbs = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing'
  $pend = $false; $why = @()
  if (Test-Path "$cbs\RebootPending")    { $pend=$true; $why+='CBS RebootPending' }
  if (Test-Path "$cbs\RebootInProgress") { $pend=$true; $why+='CBS RebootInProgress' }
  if (Test-Path "$cbs\PackagesPending")  { $pend=$true; $why+='CBS PackagesPending' }
  # NB: la CHIAVE SessionsPending esiste sempre su un sistema aggiornato (storico delle sessioni
  # CBS completate: sottochiavi con Complete=1, nessun valore 'Pending'). NON e' di per se' un
  # reboot pendente e un reboot non la svuota. Un reboot e' davvero in sospeso solo se esiste il
  # VALORE 'Pending' (REG_BINARY che punta a una sessione attiva) o se una sessione e' INCOMPLETA
  # (Complete<>1). Bloccare sull'esistenza della chiave e' un falso positivo (regressione fix v39).
  $sp = Get-Item "$cbs\SessionsPending" -EA SilentlyContinue
  if ($sp) {
    if ($sp.GetValueNames() -contains 'Pending') { $pend=$true; $why+='CBS SessionsPending\Pending' }
    $incomplete = @($sp.GetSubKeyNames() | Where-Object { [int]((Get-Item "$cbs\SessionsPending\$_" -EA 0).GetValue('Complete')) -ne 1 }).Count
    if ($incomplete -gt 0) { $pend=$true; $why+=("CBS SessionsPending ($incomplete sessioni incomplete)") }
  }
  if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $pend=$true; $why+='WU RebootRequired' }
  # PendingFileRenameOperations: ignora le voci VUOTE (su CachyWin resta un elemento '' residuo,
  # benigno, ricreato a ogni boot e non svuotabile da un reboot) - conta solo rename/delete reali.
  $pfro = @((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -EA SilentlyContinue).PendingFileRenameOperations | Where-Object { $_ -and $_.Trim() })
  if ($pfro.Count -gt 0) { $pend=$true; $why+=("PendingFileRenameOperations ($($pfro.Count))") }
  if ($pend) {
    W ("SERVICING/REBOOT PENDENTE rilevato ({0})." -f ($why -join ', '))
    W "Un WIM generalizzato con pending si deploya in OOBE 'Why did my PC restart?' (IMAGE_STATE_UNDEPLOYABLE)."
    W "Assestare il component store: riavviare la VM, attendere che il pending sparisca e rilanciare la cattura"
    W "(release.sh --golden lo fa automaticamente nella fase 'settle' reboot-until-clean)."
    exit 3
  }
  W "  OK: nessun servicing/reboot pendente (CBS Sessions/Packages/Reboot/InProgress, WU, PendingFileRename)."
}

# --- [2] Pulizia artefatti di build/test (mai dentro l'immagine golden) ------
foreach ($d in @('C:\build_gpui','C:\ReviOS','C:\Installers','C:\Drivers_Extra','C:\Licenses','C:\Dev','C:\Windows\Temp\pkg')) {
  if (Test-Path $d) { W "  rm $d"; Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
}
Get-ChildItem 'C:\Windows\Temp' -Force -EA SilentlyContinue | Remove-Item -Recurse -Force -EA SilentlyContinue
Get-ChildItem 'C:\Users\Administrator\AppData\Local\Temp' -Force -EA SilentlyContinue | Remove-Item -Recurse -Force -EA SilentlyContinue

# --- [3] Azzeramento stato runtime: drift baseline, JSON e log --------------
# golden-state.json (baseline drift) e i *-last.json vanno ricreati dalla DEPLOY dopo il reboot,
# non congelati nell'immagine; i log di setup non devono viaggiare nel WIM.
foreach ($f in @('golden-state.json','maintenance-last.json','selfheal-last.json','memprofile-last.json',
                 'fileassoc-last.json','appconfig-last.json','apps-last.json','winrust-last.json','diskcompact-last.json')) {
  $p = Join-Path $root $f
  if (Test-Path $p) { W "  azzero $f"; Remove-Item $p -Force -EA SilentlyContinue }
}
Remove-Item 'C:\Windows\Logs\V3*-AutoSetup.log','C:\Windows\Logs\V3*-PostBootFinalize.log' -Force -EA SilentlyContinue
Remove-Item 'C:\Windows\Panther\*.log' -Force -EA SilentlyContinue
try { wevtutil el | ForEach-Object { wevtutil cl $_ 2>$null } } catch {}

# --- [4] Marcatore golden (sopravvive a /generalize: sta in ProgramData) -----
# V36-AutoSetup lo rileva e salta lo step [1/7] (ReviOS/RevisionTool), gia' applicato nel WIM.
New-Item -ItemType Directory -Force -Path $root | Out-Null
$marker = [ordered]@{
  golden    = $true
  capturedAt= (Get-Date).ToString('o')
  baseVersion = '39'
  commit    = "$Commit"
  note      = 'Immagine golden: V36-AutoSetup salta il playbook ReviOS (gia applicato nel WIM).'
}
$marker | ConvertTo-Json | Set-Content -Path (Join-Path $root 'golden-image.json') -Encoding UTF8 -Force
W "  marcatore golden-image.json scritto (commit=$Commit)"

# Contesto: WSL e i pacchetti Appx per-utente sono gestibili SOLO da un utente reale (in Audit Mode
# e' l'Administrator built-in). Come SYSTEM (es. avvio via QGA) WSL non e' supportato e i pacchetti
# non sono nel contesto giusto: lo script lo segnala e salta quei passi.
$IsSystem = [System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
if ($IsSystem) { W 'ATTENZIONE: esecuzione come SYSTEM: la pulizia Appx/WSL per-utente va fatta come utente (Audit Mode). Salto [5]-[6].' }

# --- [5] Appx per-utente che bloccano /generalize ----------------------------
# Sysprep /generalize fallisce se esistono pacchetti Appx INSTALLATI per un utente ma non
# PROVISIONED a livello di sistema: li rimuoviamo (restano i provisioned, reinstallati all'OOBE).
if (-not $IsSystem) {
  try {
    $prov = @(Get-AppxProvisionedPackage -Online -EA Stop | Select-Object -Expand PackageName)
    $perUser = Get-AppxPackage -AllUsers -EA Stop | Where-Object {
      $prov -notcontains $_.PackageFullName -and -not $_.IsFramework -and $_.NonRemovable -ne $true `
        -and $_.Publisher -notmatch 'cw5n1h2txyewy'   # salta i pacchetti di sistema Microsoft
    }
    foreach ($pkg in $perUser) {
      W "  Appx per-utente non provisioned: $($pkg.Name) -> remove"
      try { Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -EA Stop }
      catch { W "    (non rimosso, ignoro: $($_.Exception.Message.Split([char]10)[0]))" }
    }
  } catch { W "  (controllo Appx saltato: $($_.Exception.Message.Split([char]10)[0]))" }
}

# --- [6] WSL per-utente che blocca /generalize -------------------------------
# Le distro WSL sono per-utente (in Audit Mode: Administrator) e possono bloccare il generalize. Il
# payload offline (wsl.msi/rootfs/docker) resta in Installers: la DEPLOY re-registra la distro per
# DevUser al primo logon (V36-PostBootFinalize/Setup-WSL2-Docker).
if (-not $IsSystem) {
  try {
    $null = Get-Command wsl.exe -EA Stop
    wsl.exe --shutdown 2>$null | Out-Null
    $list = & wsl.exe --list --quiet 2>$null
    if ($LASTEXITCODE -eq 0 -and $list) {
      foreach ($d in $list) {
        $dn = ($d -replace "`0","").Trim()
        if ($dn -and $dn -notmatch '^(Error|Wsl/|Invalid|Please|If this)') {
          W "  wsl --unregister $dn"; & wsl.exe --unregister $dn 2>$null | Out-Null
        }
      }
    } else { W '  (nessuna distro WSL registrata per questo utente)' }
  } catch { W '  (WSL non presente: nessuna azione)' }
}

# --- [6.5] CompactOS OFF prima del capture (CRITICO per il WIM golden) -------
# Il deploy applica CompactOS (`compact /compactos:always`, V36-AutoSetup) -> i file di sistema
# diventano WOF/CompactOS (reparse IO_REPARSE_TAG_WOF + stream WofCompressedData). Catturando il
# disco offline (wimlib/ntfs-3g dal block device) i file WOF finiscono nel WIM come REPARSE+stream
# anziche' contenuto piano: Windows Setup (WIMGAPI) non li decomprime nella fase EULA
# (SkuGetImageEulaAsString) e fallisce con 0x80070001 FILE_NOT_FOUND su license.rtf.
# Soluzione: decomprimere CompactOS sul volume di sistema PRIMA del sysprep/cattura -> file piani
# nel WIM (come un normale install.wim). La DEPLOY del golden ri-applica CompactOS al primo boot:
# V36-AutoSetup gira comunque sull'immagine golden (salta solo lo step [1/7] ReviOS) ed esegue
# `compact /compactos:always`, quindi nessuna perdita di risparmio disco sul deploy.
W '=== [6.5] CompactOS OFF (decompressione file di sistema prima del capture) ==='
try {
  $before = (Get-Item 'C:\Windows\System32\kernel32.dll' -EA SilentlyContinue)
  $ro = & "$env:WINDIR\System32\compact.exe" /compactos:query 2>&1
  W ("  compact /compactos:query -> " + (($ro | Select-Object -Last 1) -join ' '))
  W '  compact /compactos:never (puo'' richiedere alcuni minuti)...'
  $cc = Start-Process -FilePath "$env:WINDIR\System32\compact.exe" -ArgumentList '/compactos:never' -Wait -PassThru -WindowStyle Hidden
  W ("  compact /compactos:never exit=" + $cc.ExitCode)
  $rq = & "$env:WINDIR\System32\compact.exe" /compactos:query 2>&1
  W ("  verify -> " + (($rq | Select-Object -Last 1) -join ' '))
  $free = (Get-PSDrive C).Free; $used = (Get-PSDrive C).Used
  W ("  C: used={0:N1}GB free={1:N1}GB (CompactOS disattivato: WIM conterra' file piani)" -f ($used/1GB),($free/1GB))
} catch { W ("  ATTENZIONE: decompressione CompactOS fallita: " + $_.Exception.Message) }

# --- [6.6] v40: file piani anche nelle cartelle app (LZX = WOF, stesso problema di CompactOS) e WinRust tolto:
# i suoi task portano il SID dell'utente di deploy, che non esistera' piu'. V36-AutoSetup lo reinstalla dal payload.
foreach ($step in @(@('CachyWin-WinRust.ps1', @{ Remove = $true }), @('CachyWin-DiskCompact.ps1', @{ Undo = $true; MaxSeconds = 900 }))) {
  $f = Join-Path 'C:\Program Files\CachyWin' $step[0]; $a = $step[1]
  if (Test-Path $f) {
    try { $r = & $f @a; W ("  [6.6] " + $step[0] + ' ' + ($r | ConvertTo-Json -Compress -Depth 3)) }
    catch { W ("  [6.6] ATTENZIONE " + $step[0] + ': ' + $_.Exception.Message) }
  }
}

# --- [7] Rimozione account di deploy + sysprep /generalize /oobe /shutdown ----
# CRITICO per il DEPLOY golden: un'immagine generalizzata NON deve contenere gli account locali
# che l'autounattend ricrea nel pass oobeSystem. Se DevUser (e il temporaneo defaultuser0) restano
# nel WIM, al deploy l'OOBE tenta di ri-creare DevUser gia' esistente -> conflitto -> CloudExperience
# Host (WWAHost.exe) va in hang (offline, nessun input interattivo): OOBE non completa, la licenza OEM
# non si ri-applica (LicenseStatus resta 5) e golden-state.json non viene scritto. Rimuovendo gli
# account prima del /generalize l'immagine diventa "user-less" (come una cattura Audit Mode): al deploy
# l'OOBE crea DevUser pulito e il FirstLogon ri-provisiona (payload da $OEM$) -> LicenseStatus=1.
# Non si puo' cancellare l'utente CORRENTE: se giriamo come DevUser deleghiamo a un task SYSTEM
# (logoff + rimozione account + sysprep); come Administrator (Audit Mode) o SYSTEM lo facciamo inline.
$finalizePs = Join-Path $env:TEMP 'golden-finalize.ps1'
$finalizeBody = @'
$ErrorActionPreference = 'Continue'
function L($m){ $s="[$(Get-Date -Format HH:mm:ss)] $m"; Write-Host $s; Add-Content -Path 'C:\Windows\Temp\golden-finalize.log' -Value $s -EA SilentlyContinue }
L 'golden-finalize: rimozione account di deploy prima del sysprep'
# 1) logoff sessioni interattive degli account di deploy (profilo non cancellabile se caricato)
foreach ($u in @('DevUser','defaultuser0')) {
  try {
    $q = (quser 2>$null) | Where-Object { $_ -match "(?i)\b$u\b" }
    foreach ($line in $q) {
      $id = ($line -replace '^[>\s]*\S+\s+\S*\s+(\d+).*','$1')
      if ($id -match '^\d+$') { L "  logoff $u sessione $id"; logoff $id 2>$null }
    }
  } catch {}
}
Start-Sleep -Seconds 20   # attende lo scaricamento di NTUSER.DAT dopo il logoff
# 2) rimozione profilo (con retry: il profilo non si cancella finche' l'hive e' caricato) + account + cartella
foreach ($u in @('DevUser','defaultuser0')) {
  for ($try=1; $try -le 5; $try++) {
    $prof = Get-CimInstance Win32_UserProfile -EA SilentlyContinue | Where-Object { $_.LocalPath -and ($_.LocalPath -split '\\')[-1] -ieq $u }
    if (-not $prof) { break }
    try { L "  rimuovo profilo $($prof.LocalPath) (tentativo $try)"; Remove-CimInstance $prof -EA Stop; break }
    catch { L "    profilo ancora in uso, riprovo tra 10s"; Start-Sleep -Seconds 10 }
  }
  try { if (Get-LocalUser -Name $u -EA SilentlyContinue) { L "  Remove-LocalUser $u"; Remove-LocalUser -Name $u -EA SilentlyContinue } } catch {}
  # cancella la cartella residua (se il profilo era ancora caricato al momento di Remove-CimInstance)
  $dir = "C:\Users\$u"
  if (Test-Path $dir) {
    L "  cancello cartella residua $dir"
    try { takeown /F $dir /R /D Y 2>$null | Out-Null; icacls $dir /grant Administrators:F /T /C 2>$null | Out-Null } catch {}
    Remove-Item $dir -Recurse -Force -EA SilentlyContinue
    if (Test-Path $dir) { cmd /c "rmdir /S /Q `"$dir`"" 2>$null | Out-Null }
    if (Test-Path $dir) { L "    ATTENZIONE: $dir non completamente rimossa (verra' ripulita offline o riusata dall'OOBE)" }
  }
}
# 3) rimozione task one-off di cattura/finalize (non devono finire nel WIM)
foreach ($tn in @('CachyGoldenCapture','GoldenFinalizeSysprep')) { schtasks /Delete /TN $tn /F 2>$null | Out-Null }
# 4) sysprep (argomenti iniettati da capture-golden.ps1 -SysprepArgs; default VM-optimized /mode:vm)
$sp = 'C:\Windows\System32\Sysprep\sysprep.exe'
Remove-Item 'C:\Windows\System32\Sysprep\Panther\*' -Recurse -Force -EA SilentlyContinue
$spArgs = '__SYSPREP_ARGS__'
L "avvio sysprep $spArgs"
Start-Process -FilePath $sp -ArgumentList $spArgs -Wait
L 'sysprep terminato (la VM si spegne); se fallisce vedi Sysprep\Panther\setuperr.log'
'@
# Inietta gli argomenti sysprep scelti (single-quoted here-string -> sostituzione del token).
$finalizeBody = $finalizeBody.Replace('__SYSPREP_ARGS__', $SysprepArgs)
W "  sysprep args per il finalize: $SysprepArgs"
Set-Content -Path $finalizePs -Value $finalizeBody -Encoding UTF8 -Force

$me = ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -replace '.*\\',''
if ($me -ieq 'DevUser') {
  W "  Esecuzione come DevUser: delego logoff+rimozione account+sysprep a un task SYSTEM (GoldenFinalizeSysprep)."
  $cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$finalizePs`""
  schtasks.exe /Create /TN GoldenFinalizeSysprep /TR $cmd /SC ONCE /ST 23:59 /RU SYSTEM /RL HIGHEST /F | Out-Null
  schtasks.exe /Run /TN GoldenFinalizeSysprep | Out-Null
  W "  Task SYSTEM avviato: la VM si spegnera' dopo la rimozione account + sysprep."
} else {
  W "  Esecuzione come $me (non-DevUser): rimozione account + sysprep inline."
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $finalizePs
}
