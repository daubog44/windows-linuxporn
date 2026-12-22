# CachyWin Golden Image pipeline (v36)

Obiettivo: ridurre l'installazione pulita da ~40 minuti (ReviOS CLI + app + NGEN + DISM a ogni deploy)
a pochi minuti, mantenendo lo stesso output finale e gli stessi script di manutenzione/self-healing.

## Come funziona

1. **Reference VM in Audit Mode** — `golden/start-audit.sh reseal 9002 <src-iso>` (DETERMINISTICO):
   inietta nel pass `specialize` dell'autounattend un ultimo comando
   `sysprep /audit /reboot` e costruisce una ISO audit one-off. L'autounattend sopprime l'OOBE e crea
   DevUser in AutoLogon, quindi il solo `sendkey ctrl-shift-f3` è una corsa: resta come fallback
   (`start-audit.sh sendkey ...`). In Audit Mode l'Administrator built-in accede senza OOBE.
2. **Convergenza** — nella VM in Audit Mode esegui lo stesso bootstrap CachyWin: `C:\Windows\Setup\Scripts\V30-AutoSetup.ps1`
   (il payload `$OEM$` è già applicato) e poi un reboot fa partire il task `V36-PostBootFinalize`
   (armato ONSTART), finché `cachywin-control.exe --verify --ignore-user` dà FAIL=0. `release.sh --golden`
   automatizza questo via QGA.
3. **Generalizza** — `golden/capture-golden.ps1` (dentro la VM): gate `--verify --ignore-user` BLOCCANTE,
   **gate servicing/reboot pendente BLOCCANTE** (CBS `RebootPending`/`RebootInProgress`/`PackagesPending`,
   valore `SessionsPending\Pending` o sessioni CBS incomplete `Complete<>1`, WU `RebootRequired`,
   `PendingFileRenameOperations` — NON la mera esistenza della chiave `SessionsPending`, benigna), pulizia artefatti, azzeramento
   `golden-state.json`/`*-last.json`/log, marcatore `golden-image.json`, rimozione Appx/WSL per-utente che
   bloccano il generalize, quindi `sysprep /generalize /oobe /mode:vm /shutdown /quiet`
   (**default "VM-optimized"**, roadmap punto 2 Opzione B — vedi sotto).
   - **CRITICO (settle):** il debloat ReviOS rimuove FoD lasciando una sessione CBS non assestata
     (`reboot count: 1`); catturare cosi' produce un WIM generalizzato con pending che al deploy manda
     l'OOBE in `IMAGE_STATE_UNDEPLOYABLE` ("Why did my PC restart?") → niente logon DevUser, `LicenseStatus`
     resta 5, `golden-state.json` assente. `scripts/release.sh --golden` esegue una fase **"settle"
     reboot-until-clean** (max 3 cicli) tra l'E2E gate e la cattura, che finalizza la sessione CBS PRIMA del
     sysprep; il gate pending in `capture-golden.ps1` e' la rete di sicurezza che abortisce se l'immagine e'
     ancora sporca. Per esecuzioni manuali: riavviare la VM finche' il pending non sparisce, poi catturare.
4. **Cattura WIM** — `golden/capture-wim.sh 9002 <out.wim> [label] [LZX|XPRESS|both]` (su Proxmox):
   rileva DINAMICAMENTE la partizione Windows (`winload.efi`, label `ntfslabel`) e cattura con
   `wimlib-imagex` **direttamente dal block device NTFS** (backend NTFS-3G integrato: preserva
   ACL/short-name/reparse point), **non** da una cartella montata `ntfs3`. Poi `verify`/`info`.
5. **Split + iniezione nella ISO** — `golden/build-golden-iso.sh <wim> [out-iso] [src-iso]`:
   split `install.wim` in parti da 3800 MiB e **graft di TUTTE** le `install*.swm`, copia `sources/oem`
   dal repo, rigenera ISO (`xorriso -graft-points`, `efisys_noprompt.bin`, partizione FAT32 appesa) e
   `_usb8g.img`, poi riesegue `iso/verify-v36.sh` sui due layer (override `OUT_ISO`/`OUT_USB`).
6. **Validazione** — `scripts/e2e-test.sh` (con `E2E_ISO`/`E2E_EXPECT_SHA`) sulla ISO golden: install
   pulita offline, `--verify`, `CachyWin-Maintenance` e `CachyWin-SelfHeal-WU` come su ISO normale.
   `V36-AutoSetup`, trovando `golden-image.json`, salta lo step [1/7] ReviOS (già nel WIM).

## Golden "VM-optimized" (Opzione B) — variante opzionale, NON universale

La ISO golden è una **variante opzionale per VM**: `capture-golden.ps1` usa
`sysprep /generalize /oobe /mode:vm /shutdown`. `/mode:vm` resetta il SID ma **salta la
ri-rilevazione hardware** al deploy, evitando il reseal del kernel LA57 che — sul component store
debloatato ReviOS/MicroWin e verso una CPU host senza LA57 — falliva con `c0000428`
(`STATUS_INVALID_IMAGE_HASH`) e mandava l'OOBE in **"Why did my PC restart?"** (fatale offline).
Causa radice completa in `docs/GOLDEN_OOBE_DIAGNOSIS.md`.

- **Supportata solo su VM con lo stesso profilo HW virtuale** (qui: VM Proxmox q35/OVMF, `--cpu host`).
  Microsoft **non** garantisce `/mode:vm` su hardware fisico diverso.
- La **ISO/USB normale** (full `/generalize`) resta il **default universale/real-PC** (regola 3): il
  golden non la sostituisce, la affianca per i cloni lab istantanei.
- Override: `capture-golden.ps1 -SysprepArgs '...'` o env `CACHYWIN_SYSPREP_ARGS` (es.
  `/generalize /oobe /shutdown /quiet` per tentare un golden full-HW — richiede l'Opzione A,
  riparazione integrità pre-sysprep, oggi non implementata).
- Il manifest marca la variante con `variant: golden`, `variantNote`, `sysprepMode` (solo quando l'E2E
  golden passa).

### Stato attuale (Dec 2026): causa primaria risolta, blocco secondario aperto

`/mode:vm` ha **eliminato** il reseal kernel LA57/`c0000428` (il deploy raggiunge per la prima volta
`IMAGE_STATE_COMPLETE` senza `pending.xml`/poqexec). **Ma** l'E2E golden **non passa ancora**: subito
dopo il primo OOBE, `FirstLogon.ps1` (WinUtil/ReviOS) rimuove `C:\Windows\Panther\unattend.xml` e
**riavvia durante l'OOBE** (come `defaultuser0`), lasciando l'OOBE incompleto → `windeploy` rimarca
`IMAGE_STATE_UNDEPLOYABLE` e ricompare "Why did my PC restart?" (stavolta **senza** servicing pendente).
Dettagli ed evidenze in `docs/GOLDEN_OOBE_DIAGNOSIS.md`. **Golden non ancora nel manifest** (regola 9).
Il fix (prossimo giro) e' sul flusso FirstLogon, non sugli argomenti sysprep.

## Perché è più veloce

- `install.wim` contiene già OS + ReviOS 26.10 applicato + Helium + suite Rust + dev pack + tuning.
- Setup applica WIM con `apply-image` (pochi minuti su NVMe) e gli script `FirstLogon`/`PostBootFinalize`
  riconoscono ciò che è già presente (check `Test-Path`/`Get-Service`) e completano solo ciò che manca.
- Sysprep `/generalize` azzera SID/PnP così il golden è valido su hardware diverso (driver LAN/Wi-Fi
  restano nel DriverStore dell'immagine).

## Stato

- Pipeline scripts pronti e collegati: `capture-wim.sh`, `build-golden-iso.sh`, `capture-golden.ps1`,
  `start-audit.sh` (nuovo), più `scripts/release.sh --golden` che orchestra tutto.
- Nota per-profilo (limite noto): la convergenza avviene come Administrator (Audit Mode); le app e le
  impostazioni **per-utente** (Helium/Zed in LOCALAPPDATA, distro WSL, HKCU) non sopravvivono a
  `/generalize` a meno di CopyProfile. Il payload offline resta in `Installers`, quindi il primo logon
  del DevUser fresco le reinstalla; lo step [1/7] ReviOS (macchina) è invece già nel WIM e viene saltato.
- La generazione del WIM golden richiede ~20-30 min una volta (Audit Mode + sysprep + capture) e
  ~6-8 GB di spazio su Proxmox. Eseguirla con `scripts/release.sh --golden` quando si vuole la ISO
  "istantanea"; rifare l'E2E completo sulla ISO golden (regola 9).
