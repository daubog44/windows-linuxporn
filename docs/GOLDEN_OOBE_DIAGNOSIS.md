# Golden image — diagnosi definitiva del blocco OOBE ("Why did my PC restart?")

Data: 2026-12-22 · VM 9002 (`v36-test`, sata0 = immagine golden `_v39_golden.iso` deployata) · commit d1306d1.

Questo documento sostituisce l'ipotesi del worker precedente ("componente/app mancante —
immersivecontrolpanel/Settings o FoD provisioned") con la **causa radice reale**, ricavata dai log
del deploy bloccato (ispezione offline del disco + QGA live sulla VM al momento del blocco).

## Sintomo

Deploy della ISO golden generalizzata: lo **specialize riesce**, ma l'OOBE si ferma alla pagina
`windeploy.exe` **"Why did my PC restart? … we think an update will help … connect to a network …"**
(screenshot confermato). Essendo l'installazione 100% offline, non c'è rete per l'"update" → stallo.
Nessun autologon DevUser → AutoSetup/PostBootFinalize/OEM non partono → `LicenseStatus=5`,
`golden-state.json` assente (E2E golden: `LIC=5 GS=False`, timeout convergenza, FAIL).

## Causa radice (provata)

`sysprep /generalize` rende l'immagine portabile su hardware diverso: fra l'altro **de-seleziona le
varianti kernel CPU-specifiche**. La CPU dell'host (Proxmox, Intel **i7-8565U**, Whiskey Lake) **non
supporta LA57** (paginazione a 5 livelli; solo Ice Lake-SP / Sapphire Rapids+), quindi al deploy la
riconciliazione FoD/kernel di `windeploy.exe` marca per rimozione la variante kernel **LA57**:

```
CBS: Microsoft-Windows-Kernel-LA57-FoD-Package … applicable: Absent, target: Absent,
     reboot required: True, reboot reason: STATICMARKING_BOOTCRITICAL, release type: OnDemand Pack
```

La rimozione è **boot-critical** (tocca il kernel) → richiede un reboot gestito via `pending.xml`
(`<POQ postAction="reboot">`, `SetupExecute = poqexec.exe … \WinSxS\pending.xml`). Al boot, `poqexec`
valida le operazioni in coda e **fallisce**:

```
poqexec.log:  … ValidateQueuedOps(864): c0000428
```

`c0000428 = STATUS_INVALID_IMAGE_HASH`: la validazione di integrità/hash di un file del componente
kernel LA57 **non corrisponde** al manifesto CBS. La transazione boot-critical non si finalizza →
`windeploy` interpreta i reboot ripetuti come fallimento del deploy → mostra la pagina di recovery
"serve un update via rete" (fatale offline).

Stato registro sulla VM bloccata (confermato offline, hive `SOFTWARE`/`SYSTEM`):
- `Setup\State\ImageState = IMAGE_STATE_UNDEPLOYABLE` (finale, bloccato)
- `SYSTEM\Setup`: `OOBEInProgress=1`, `CmdLine=oobe\windeploy.exe`, `SetupPhase=4`, `SetupType=2`,
  `GeneralizationState=7`, `RespecializeCmdLine=Sysprep\sysprep.exe /respecialize /quiet`
- `pending.xml=True`, CBS `RebootPending=True`, `RebootInProgress=True`
- `DevUser` viene creato dall'unattend oobeSystem, ma `AutoAdminLogon` resta vuoto e l'OOBE non
  completa (processi `windeploy`/`oobeldr`/`msoobe` in ciclo a ogni boot).

## Due fatti che cambiano la strategia

1. **Il loop è auto-rigenerante al deploy.** Azzerando `pending.xml` + `SetupExecute` + i flag CBS e
   riavviando (test eseguito), `windeploy` **ricrea** identico il reseal LA57 e torna sulla stessa
   pagina. Quindi NON si sblocca intervenendo lato deploy (specialize/unattend/pulizia pending): il
   fix deve stare **a monte**, prima/durante la cattura (pre-sysprep). La fase "settle
   reboot-until-clean" in `release.sh` **non** può aiutare: il reseal LA57 non è un pending preesistente
   da assestare, è **generato ex-novo dal generalize al deploy**.

2. **Non è un singolo componente mancante, è integrità del component store.** LA57 **non** è una
   capability/optional-feature rimovibile (`Get-WindowsCapability`/`Get-WindowsOptionalFeature` non lo
   elencano; esistono solo 4 pacchetti CBS: `Kernel-LA57-FoD-merged`, `…-FoD-Package-Wrapper`,
   `…-FoD-Package`, `Package-OS-Kernel-LA57`). Su un'immagine Microsoft standard la rimozione LA57 al
   generalize-deploy verso CPU non-LA57 (la maggioranza dei PC) **riesce**; qui fallisce la validazione
   hash. `sfc`/CBS segnalano inoltre molte incoerenze **"Found satellite package that does not match"**
   dovute alla rimozione FoD aggressiva di ReviOS. Conclusione: **incompatibilità strutturale fra il
   component store fortemente debloatato (ReviOS/MicroWin) e il percorso `sysprep /generalize` +
   `windeploy` (reseal kernel boot-critical con validazione integrità)**, non un file/app da
   ripristinare.

## Perché l'ipotesi precedente (Opzione 1 "componente mancante") non si applica

La pagina non deriva da CloudExperienceHost/Settings/AAD mancanti (tutti presenti): deriva dal
fallimento della finalizzazione servicing boot-critical (`c0000428`) **prima** che l'OOBE interattivo
parta. "Preservare un componente rimosso" non ha un bersaglio: il problema è l'**integrità** del
componente kernel che il generalize vuole rimuovere, non la sua assenza.

## Opzioni di sblocco (riviste, con evidenze)

Nota trasversale: la cattura golden avviene su VM (CPU host senza LA57). Qualsiasi deploy generalizzato
"full-HW" verso una CPU senza LA57 ripercorre lo stesso reseal: il problema non è specifico della VM
9002, è del binomio generalize-full + store debloatato.

- **A) Riparare l'integrità del component store prima del sysprep (mantiene generalize/portabilità).**
  Cablare la `install.wim` Microsoft pulita (già su Proxmox in `_v36.iso`) come sorgente di
  `DISM /online /Cleanup-Image /RestoreHealth /Source:wim:<install.wim>:1 /LimitAccess` **dentro** la
  VM di cattura (richiede di copiare/montare la WIM pulita nella VM: la pipeline è offline), più
  `StartComponentCleanup`. Obiettivo: riallineare gli hash dei file LA57 così che il reseal
  boot-critical validi al deploy. Pro: unica opzione che preserva la portabilità full-HW (regola 3).
  Contro: complessità pipeline offline + confidenza media (lo store debloatato può avere più incoerenze
  oltre LA57). Costo: ≥1 iterazione (~3h).

- **B) Golden "VM-optimized": `sysprep /generalize /mode:vm` (oppure `/oobe` senza `/generalize`).**
  `/mode:vm` resetta il SID ma **salta la ri-rilevazione hardware** (incluso il reseal kernel che
  fallisce), pensato esattamente per immagini golden deployate su VM. Pro: confidenza alta per i deploy
  su VM (uso principale del golden: cloni istantanei su Proxmox/lab). Contro: Microsoft non garantisce
  `/mode:vm` (né il non-generalize) su hardware fisico diverso → **non universale** (regola 3). Scelta
  di prodotto: la ISO golden diventa una **variante opzionale per VM**, con la ISO normale generalizzata
  come default universale/real-PC. Costo: 1 iterazione (~3h), modifica minima (`capture-golden.ps1`).

- **C) Golden meno debloatato** solo per la variante golden (profilo ReviOS conservativo che non lascia
  il component store incoerente), tenendo il debloat pieno sulla ISO normale. Costo/effetto incerti.

- **D) Rinunciare al golden**: la ISO normale resta il default (convergenza ~47 min). Nessun rischio.

## Raccomandazione

La scelta tocca una **garanzia core** (generalize full-HW ↔ portabilità real-PC, regola 3) e va presa
dal proprietario. Raccomandazione tecnica: **B** (golden come variante VM con `/mode:vm`), perché
l'uso reale del golden è il clone istantaneo su VM di lab e la ISO normale resta il percorso
universale/real-PC. Se si vuole il golden universale, serve **A** (riparazione integrità con sorgente
pulita), più costosa e incerta. In entrambi i casi la regola 9 impone l'E2E completo sulla ISO golden
su VM 9002 prima di dichiarare chiuso il punto 2; **A** richiede inoltre una validazione su hardware
reale che il lab non copre.

## Decisione e implementazione (Opzione B)

Il proprietario ha scelto **B**. Implementazione (commit di questo giro):

- `golden/capture-golden.ps1`: nuovo parametro `-SysprepArgs` (default
  `/generalize /oobe /mode:vm /shutdown /quiet`, override anche via env `CACHYWIN_SYSPREP_ARGS`). Gli
  argomenti vengono iniettati nel task `GoldenFinalizeSysprep` (sostituzione del token
  `__SYSPREP_ARGS__` nell'here-string del finalize).
- `scripts/release.sh --golden`: logga la modalità VM-optimized e scrive nell'entry manifest
  `variant: golden` i campi `variantNote` (limite VM-only, non real-PC) e `sysprepMode`, più
  `usbImg` del golden quando presente.
- Perché risolve il blocco: `/mode:vm` **salta la ri-rilevazione hardware** al deploy, quindi
  `windeploy` **non** riesegue la riconciliazione kernel CPU-specifica che marcava LA57 per rimozione
  boot-critical → niente `pending.xml` LA57 → niente `poqexec … c0000428` → niente pagina
  "Why did my PC restart?". Il reset del SID resta (immagine non clonabile a SID duplicato).
- Limite dichiarato: `/mode:vm` è garantito da Microsoft solo per deploy su **VM con lo stesso profilo
  HW virtuale**. La ISO golden è perciò **variante opzionale VM**; la ISO/USB normale (full generalize)
  resta il **default universale/real-PC**. Per un golden universale servirebbe l'Opzione A (tenuta
  come percorso futuro).
- Validazione (regola 9): E2E completa sulla ISO golden su VM 9002 — esiti/tempi reali sotto.

## Esito E2E golden con `/mode:vm` (Dec 2026, VM 9002) — causa primaria risolta, blocco secondario

La pipeline `scripts/release.sh v39 --golden-only` e' girata interamente:

| Fase | Esito/tempo |
|---|---|
| Gate E2E ISO normale (`_v39.iso`) | **CONVERGED 2856s**, `LicenseStatus=1` |
| Settle component store | CLEAN (nessun pending reale) |
| capture-golden `/mode:vm` + sysprep | OK (VM shutdown) |
| capture-wim LZX | **370s**, WIM **5.639.021.459 B** (5,3 GiB) |
| build-golden-iso + verify 2 layer | OK (XOK, GOLDEN_ISO_DONE) |
| **E2E ISO golden (deploy)** | **FAIL** (bloccato, vedi sotto) |

**1. Causa primaria LA57/`c0000428` RISOLTA da `/mode:vm` (provato sulla VM deployata):**
- `C:\Windows\WinSxS\pending.xml` **assente**; `SetupExecute` **vuoto**; `poqexec.log` **vuoto**; CBS
  `RebootPending=False`; **nessun `LA57`/`c0000428`/`STATICMARKING`** nei log del deploy.
- Il **primo** OOBE raggiunge per la prima volta `ImageState=IMAGE_STATE_COMPLETE`, `OOBEInProgress=0`,
  processi `windeploy`/`msoobe`/`oobeldr` terminati, `msoobe.log`: "Successfully installed Windows
  Recovery Environment". Conferma che la rimozione boot-critical del kernel non avviene piu'.

**2. Blocco SECONDARIO (nuovo, isolato): `FirstLogon.ps1` riavvia durante l'OOBE.**
- `C:\Windows\Setup\Scripts\FirstLogon.log`: la customizzazione WinUtil/ReviOS **rimuove
  `C:\Windows\Panther\unattend.xml`** (primo comando) e termina con
  `"First-logon customization complete. Restarting the computer."` — eseguita come **`defaultuser0`**
  (l'account temporaneo OOBE), **prima** che DevUser faccia autologon.
- Al reboot successivo (`setupact.log`: `OrchestrateUpdateImageState: IMAGE_STATE_UNDEPLOYABLE`,
  `CBS Running under Setup's OOBE boot`) `windeploy` non puo' riprendere l'OOBE (unattend rimosso,
  OOBE interrotto da un restart imprevisto) → rimarca **`IMAGE_STATE_UNDEPLOYABLE`** e **ricompare
  "Why did my PC restart?"** — ma **senza servicing pendente** (pending.xml=False, poqexec vuoto),
  quindi **non e' piu' LA57**: e' l'**handoff OOBE→FirstLogon→autologon** sul deploy generalizzato.
- Stato bloccato: `AutoAdminLogon` vuoto, `AutoLogonCount` vuoto, nessuna sessione (`quser` vuoto),
  RunOnce (`oem.ps1`, `Setup-OpenSSH`, `FirstLogon`) ancora pendenti → `oem.ps1` non parte →
  `LicenseStatus=5`, `golden-state.json` assente → E2E golden FAIL.
- Perche' il normale non si rompe: sul clean install `FirstLogon` gira come **DevUser dopo** l'OOBE e
  il restart atterra sul desktop; sul golden generalizzato gira come `defaultuser0` **dentro** l'OOBE e
  il restart lo lascia incompleto.
- Screenshot: `root@192.168.0.200:/root/golden_diag/golden_whyrestart_mode_vm.png`.

**Next step (prossimo giro, ~2,5h, tocca il flusso FirstLogon ReviOS):**
1. Rendere `FirstLogon.ps1` **idempotente/non-riavviante quando gira sotto OOBE o come `defaultuser0`**
   su un'immagine golden (es. guardia col marcatore `golden-image.json` o check `OOBEInProgress=1`:
   rimandare il restart WinUtil a dopo l'autologon DevUser), **senza** rimuovere `unattend.xml` finche'
   l'OOBE non e' completo.
2. In alternativa: capture golden che **non ri-esegue l'OOBE** (profilo che preserva autologon/stato),
   oppure Opzione A (riparazione integrita' + generalize full-HW).
Non e' un semplice "retry" di sysprep args: ripeterlo cosi' com'e' si rifermerebbe allo stesso punto.
**Golden NON nel manifest (regola 9 non soddisfatta); ISO/USB normale v39 invariata.**

## Fix del blocco secondario — guardia golden in `FirstLogon.ps1` (Dec 2026)

Implementata l'opzione 1 del next step (la meno invasiva, mirata).

**Scoperta sul percorso di deploy (importante).** L'unattend **reale** usato dal deploy NON è generato
da `autounattend.tpl` + `prep.ps1`: quel percorso è **legacy e non viene mai invocato**. Il `boot.wim`
della base ha un `winpeshl` che lancia `sources/oem/run.cmd`, che chiama **`prep.cmd`**, che **assembla
l'unattend concatenando `tpl_1.part + <DiskID> + tpl_2.part + <PartID> + tpl_3.part`** (≈47 KB,
esattamente l'unattend osservato sulla VM, `C:\Windows\Panther\unattend.xml`), poi lancia
`setup.exe /unattend:X:\Windows\Temp\unattend.xml`. Quindi la sorgente **attiva** di `FirstLogon.ps1`
è **`iso/assets/oem/tpl_3.part`**, non `autounattend.tpl` (che è ~85 KB e diverge dai `.part`: è una
variante non usata). Il primo tentativo di fix sul solo `autounattend.tpl` è risultato inefficace: sul
deploy la `FirstLogon.ps1` scritta dall'ExtractScript dell'unattend assemblato dai `.part` **non**
conteneva la guardia (`CachyGolden count=0`). Il fix definitivo è in **`tpl_3.part`** (e, per coerenza,
anche in `autounattend.tpl`).

**Scoperta ulteriore (la decisiva).** Anche dopo aver messo la guardia in `tpl_3.part` e averla
propagata ai layer ISO9660 **e** FAT32 della ISO golden, il deploy continuava a scrivere la vecchia
`FirstLogon.ps1` (`CachyGolden=0`, unattend 47385 B). Motivo: `prep.cmd`/`prep.ps1`/`run.cmd` e i
`tpl_*.part` che girano in WinPE **non** vengono letti dall'ISO/USB ma da **`X:\sources\oem`, cioè la
copia BAKATA dentro `boot.wim` (image 2 "Windows Setup")**. `boot.wim` è caricato come `X:` dal
RAM-disk WinPE; `X:\sources\oem\prep.cmd` assembla l'unattend dai `tpl_*.part` **interni a boot.wim**,
fermi alla data di creazione del `boot.wim` (15 Dic, `tpl_3.part` 43585 B, `CachyGolden=0`). Né
`build-v36.sh` né `build-golden-iso.sh` aggiornavano quella copia. **Fix (solo nella build golden,
scope VM):** `build-golden-iso.sh` ora, con `inject_oem_bootwim`, aggiorna `boot.wim` image 2
`/sources/oem` con i soli **file-script** del repo (`tpl_*.part`, `run.cmd`, `prep.cmd`, `prep.ps1`,
`autounattend.tpl`, `oem.ps1`, `oem_act.ps1` — **NON `pkg`**, rule 10) via
`wimlib-imagex update --rebuild`, e copia lo stesso boot.wim aggiornato nel layer FAT32/part2 (quello
che la VM/USB caricano). La ISO normale non è toccata (il suo `boot.wim` resta invariato: la guardia è
comunque inerte senza il marcatore). Nota per il proprietario: la copia di `sources/oem` dentro
`boot.wim` è un punto di staleness latente anche per la ISO normale (gli script WinPE lì non si
aggiornano con i rebuild); finora irrilevante perché `FirstLogon.ps1` fa solo da bootstrap e richiama
`V30-AutoSetup` (aggiornato via `$OEM$`).

In testa alla `FirstLogon.ps1` generata:

```powershell
$CachyGolden = Test-Path -LiteralPath 'C:\ProgramData\CachyWin\golden-image.json';
```

- **Rimozione `unattend.xml`:** il primo elemento di `$scripts` ora costruisce `$removePaths` con solo
  `Wifi.xml` e `Windows.old`; aggiunge `C:\Windows\Panther\unattend.xml` e `unattend-original.xml`
  **solo se `-not $CachyGolden`**. Sul golden l'unattend resta in place finche' l'OOBE non ha finito.
- **Restart:** `V30-AutoSetup` gira comunque (inline in FirstLogon) e **arma i task ONSTART/SYSTEM**
  `OemActivatePostReboot` (licenza, se `LicenseStatus<>1`) e `V36-PostBootFinalize` (golden-state).
  Poi, prima dell'attesa `UserOnce.complete` e del `Restart-Computer -Force` finale, se `$CachyGolden`
  lo script logga e fa **`return`**: niente restart durante l'OOBE. L'OOBE completa da solo, **riavvia**
  verso l'**autologon DevUser** (`<AutoLogon>` LogonCount=2 dell'oobeSystem), e in quel boot i task
  ONSTART (SYSTEM, indipendenti dall'utente) applicano la licenza (`LIC=1`) e scrivono
  `golden-state.json` (`GS=True`). Nota: V30-AutoSetup col marcatore golden salta lo step [1/7] ReviOS.

**Perche' il marcatore e' il discriminatore giusto:** `golden-image.json` lo scrive `capture-golden.ps1`
in `C:\ProgramData\CachyWin` (fuori dai profili utente) e **sopravvive a `/generalize`**. Esiste **solo**
sul deploy golden; sull'installazione universale normale e' assente → `$CachyGolden=$false` → FirstLogon
rimuove `unattend.xml` e riavvia **esattamente come prima** (nessuna regressione). Verifiche locali:
`[xml]::Load` del template OK (ben-formato), `[Parser]::ParseInput` della `FirstLogon.ps1` estratta OK.

**Perche' il fix non richiede una nuova cattura:** `FirstLogon.ps1` non vive nel WIM: viene scritta
all'`specialize` del deploy dall'ExtractScript dell'unattend, che a sua volta deriva da
`sources/oem/autounattend.tpl` dell'**ISO**. `build-golden-iso.sh` copia `iso/assets/oem/` dal repo nella
ISO golden. Quindi basta **ricostruire la ISO golden dal WIM golden esistente** (`70c4cff…`, OS invariato)
col repo aggiornato; l'E2E completa sulla ISO golden copre comunque la regola 9.

Esito E2E golden del fix: vedi sezione sotto (aggiornata dopo la corsa su VM 9002).

## Riproduzione / artefatti

- Log estratti offline: `root@192.168.0.200:/root/golden_diag/` (Panther setupact/setuperr,
  Sysprep Panther, unattend.xml).
- Screenshot pagina: catturati via `qm monitor 9002` → `screendump` (PPM→PNG).
- Script di diagnosi QGA usati: `root@192.168.0.200:/root/live*.ps1`, `mount_diag.sh`, `reg_diag.sh`,
  `cbs_diag.sh` (sola lettura, non distruttivi).
- VM 9002 lasciata **stopped** (non distrutta); VM 9001 mai toccata.

## Causa del finalizer bloccato (`FIN=True`, `GS=False`) — 24 Dic 2026

L'ipotesi della contesa di handle sulla hive `HKU\CachyWinDefault` (commit `6971206`) era **errata**.
Riga di comando del processo bloccato sulla VM 9002 (stato Golden6):

    reg.exe add HKU\CachyWinDefault\...\explore\command /v DelegateExecute /t REG_SZ /d  /f

PowerShell 5.1 elimina gli argomenti vuoti: `/d "" /f` diventa `/d /f`, `reg.exe` salva `/f` come dato e
non ha piu' il flag force. Se il valore non esiste non chiede nulla (install normale); se esiste gia'
(hive Default catturata nel golden) attende risposta a "Value exists, overwrite(Yes/No)?" per sempre.
Riprodotto con una chiave di prova: prima scrittura OK, seconda bloccata, dato salvato = `/f`.
Uccidere un `reg.exe` faceva quindi avanzare solo fino al `DelegateExecute` successivo.

Effetto anche sull'install normale: `DelegateExecute=/f` invece di stringa vuota nella hive Default.

Fix: scritture .NET (`Registry.Users.CreateSubKey/SetValue`) con chiusura delle chiavi; l'unload conserva
il timeout di 25 s. Provato su una copia della hive con i valori gia' presenti: 0,28 s, unload rc=0.
**Da fare:** rebuild ed E2E (golden e normale, il file e' condiviso).

**Finalizer completo provato sulla VM 9002 (stato Golden6, 24 Dic 2026):** script corretto (`e96c801`)
copiato sulla VM e lanciato dal task originale. Concluso in 260 s (23:17:48 → 23:22:08): blocco [2b]
sotto 1 s, hive smontata rc=0, `DelegateExecute` vuoto nella hive Default, `golden-state.json` scritto,
task auto-rimosso. Tempi principali: [2/10] memoria/storage 144 s, [8/10] NGEN/DISM 48 s, [5/10] ETW 20 s.
`Disable-MMAgent` non c'entra (al massimo ~2 s a chiamata): il ritardo dello step [2/10] erano 90 `Get-ScheduledTask` per nome in
`CachyWin-MemoryProfile.ps1`. Con due enumerazioni complete lo script passa da ~142 s a 13,8 s; il finalizer intero non e' stato rimisurato.
Non sostituisce l'E2E: nessuna ISO e' stata ricostruita con il fix.

## ✅ ESITO FINALE — E2E golden PASS, PUNTO 2 CHIUSO (25 Dic 2026)

ISO ricostruite col fix (finalizer .NET `e96c801`/`5d8f3a0` + memprofile 2-enumerazioni `04f3e68`) ed E2E
complete eseguite sulla VM 9002 (clean install offline).

- **ISO normale `_v39.iso`** (build 420 s, SHA256 `219574a6…b1c354`, 12.859.500.544 B): `E2E_RESULT=PASS`
  (FAILS=0), convergenza 2785 s, `LicenseStatus=1`, **manutenzione 137,9→29,3 s**, **self-heal 128,9→16,9 s**,
  `--verify` DevUser PASS=55 FAIL=0 / SYSTEM 51/0/4. `DelegateExecute` ora stringa vuota nella hive Default
  (non piu' `/f`).
- **ISO golden `_v39_golden.iso`** (ricostruita **dal WIM esistente** `70c4cffe…` + `SRC=_v39.iso`, nessuna
  ri-cattura; build 936 s, split WIM 85 s cache MISS; SHA256 `e05c6204…422386`, 17.224.826.880 B):
  **`E2E_RESULT=PASS` (FAILS=0)**. Traiettoria del deploy golden osservata via QGA:
  - handoff OOBE **superato** (QGA risponde a 1163 s: la guardia `golden-image.json` in `tpl_3.part`/
    `FirstLogon.ps1` ha impedito il restart sotto OOBE; `AutoAdminLogon=1`);
  - `PKG=True` → **`LIC=1`** (licenza OEM offline applicata) a 1276 s;
  - `V36-AutoSetup` gira saltando lo step [1/7] ReviOS (marker golden), applica CompactOS/MMAgent, arma i
    task ONSTART e riavvia;
  - **finalizer `V36-PostBootFinalize` `FIN=True`** a 1859 s → scrive **`golden-state.json` (`GS=True`)** a
    2034 s (blocco [2b] .NET senza hang) → **auto-rimosso `FIN=False`** a 2068 s;
  - **CONVERGED a 2098 s** (~35 min, vs 2785 s ISO normale: ReviOS gia' nel WIM).
  - Manutenzione ok 28,3 s drift 0, self-heal ok 16,9 s 15/15, persistenza dopo reboot OK, `--verify`
    DevUser PASS=55 FAIL=0 / SYSTEM 51/0/4.

**Criteri di release soddisfatti** (`LicenseStatus=1` + `--verify FAIL=0` + JSON dei task scritti): la golden
e' stata aggiunta a `releases/manifest.json` come `variant: golden` (VM-optimized `/mode:vm`). La ISO/USB
**normale** resta il default universale/real-PC; la golden e' variante opzionale solo per VM con lo stesso
profilo HW virtuale. L'`oem-provision.exe` resta invariato (rule 10); `LicenseStatus=1` e' l'esito atteso.

**Perf (richiesta del proprietario, punto 2 D):** fix memprofile → manutenzione/self-heal/finalizer molto
piu' rapidi (numeri sopra); cache dello split WIM in `build-golden-iso.sh` (cache HIT salta 85 s quando il
WIM non cambia); hash ISO+USB in parallelo; poll E2E a 20 s + meno sleep fissi (criteri di release
invariati). `wimlib split` e `xorriso` restano single-thread I/O-bound (non parallelizzabili): il guadagno
vero e' **non ri-catturare il WIM e non rifare lo split** quando cambiano solo gli script fuori dal WIM.
Collo di bottiglia residuo verso i ~10 min: la sequenza **seriale di primo boot** (AutoSetup CompactOS/NGEN/
DISM + due reboot, ognuno con l'attesa OOBE/windeploy), non l'apply del WIM (pochi minuti).

## Perf primo boot golden — round v39 (26 Dic 2026): 2098 → 1975 s (−123 s, E2E golden PASS)

Con il blocco OOBE risolto e la golden nel manifest, questo round attacca la **sequenza seriale di
primo boot** post-QGA (l'unica parte ottimizzabile lato CachyWin; `0→QGA` ~1201 s = apply WIM LZX
5,6 GB + OOBE e `LIC=1` ~1270 s restano fuori). Modifiche (commit `ab6276a`):

- **`V36-AutoSetup.ps1`:** gli installer machine-wide (7-Zip, Git, Node.js, Python, Everything, Argus,
  WezTerm, DigUp) si saltano se il binario finale è già presente. Su golden `Program Files`/HKLM
  sopravvivono a `/generalize` e sono già nel WIM → l'installer è ridondante. Collegamenti e chiavi
  **per-utente** (azzerati dal nuovo profilo) restano fuori dal guard → sempre riscritti. Idempotente:
  su install normale pulito nulla è preinstallato → gli installer girano come prima (zero regressioni).
- **`V36-PostBootFinalize.ps1`:** su golden si salta solo **NGEN `executequeueditems`** (native image
  cache a livello macchina già nel WIM). **`DISM StartComponentCleanup /ResetBase` resta eseguito**.

**Variante scartata (misurata):** saltare anche `ResetBase` su golden portava la convergenza a **1908 s
(−190 s)** ma lasciava il component store non ripulito → la prima manutenzione passava da **28 s a 75 s**
(TrustedInstaller attivo durante il cleanup), il **drift audit** segnava **+1 svc** (nuovo WARN) e `C:`
cresceva di ~0,45 GB. Il guadagno (~48 s) non giustifica la regressione → `ResetBase` mantenuto.

**E2E golden `_v39_golden.iso` (`3b0fad8b…a06d`, VM 9002):** `E2E_RESULT=PASS` FAILS=0, convergenza
**1975 s** (QGA 1201 s, `LIC=1` 1270 s, `FIN=True` 1848 s, `GS=True` 1944 s), `LicenseStatus=1`,
manutenzione ok 27,6 s **drift 0**, self-heal ok 16,7 s 15/15, `--verify` **DevUser 55/0/0** / SYSTEM
51/0/4 (audit pulito). Verifier `cachywin-control.exe` **non modificato** (end-state identico).

**Pavimento ai ~10 min:** `0→QGA` ~1201 s domina ed è apply WIM LZX + OOBE, fuori dagli step CachyWin.
Tagliarlo richiederebbe un WIM più veloce da applicare (ricompressione XPRESS, più grande ma apply più
rapido — da misurare) o meno OOBE (Opzione A / full-HW). Lavoro futuro, non in questo round.
