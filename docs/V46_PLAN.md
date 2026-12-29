# CachyWin v46 - piano e tracciamento (fonte unica per il rilascio)

Obiettivo: **chiudere la v46** con una ISO verificata, installabile su PC fisico, senza app opzionali/fallback,
**RAM a riposo < 1 GB**, documentazione e verifiche aggiornate. Le decisioni estese stanno in `QUEUE.md`
(sezione "v46 - SPEC AUTOREVOLE"); qui c'e' la checklist operativa con lo stato.

Legenda: [x] fatto e committato sul branch `v46` - [ ] da fare - [~] da verificare in E2E v46

## STATO ORA (p30, 2026-12-29) — **v46 RILASCIATA**

**v46 rilasciata.** Tag `v46` su `main` (origin Proxmox e GitHub). Entrambe le E2E su VM 9002 (100% offline) PASS, `FAILS=0`.

- **Tag/commit**: tag annotato `v46` → `8fba0e9` su `origin/main` (Proxmox); `main` GitHub (lineage orfano senza
  `wsl.msi`) → `66c499e`, tag GitHub `v46` → `66c499e`. Ulteriori commit housekeeping su `main`: `0484e47` (trim
  v43/v44 + URL IA nel manifest) e il commit di questo aggiornamento docs.
- **Release GitHub** (solo netinstall): <https://github.com/daubog44/windows-linuxporn/releases/tag/v46> —
  `CachyWin-v46-net.iso` (`bc8ee240…`, 841 216 000 B) + `SHA256SUMS.txt` + `download-release.sh` + (dall'Action
  `release.yml`) `manifest.json`, `SHA256SUMS.manifest.txt`, 3 screenshot. Corpo note = sezione CHANGELOG v46.
- **Mirror netinstall globale**: release `netinstall-v46` — 397 asset (390 parti blob content-addressed + manifest
  firmato Ed25519 schema-1/2, `netinstall.pub`, `_v46_net.iso`, `_v46_net_usb.img`). Self-test publish OK.
- **Mirror LAN v46**: `http://192.168.0.200:8099/v46` attivo (manifest `f88aef01…`, 427 file / 6 793 655 265 B).
- **`components.json`**: `update-publish.sh index --check` = EXIT 0 (coerente).
- **`updates-stable`**: NON ripubblicato (non coerente: `payloadVersion` fermo a 0.44.2 mentre scripts/appconfig/
  appstore-catalog hanno contenuto nuovo → collisione versione/hash). Vedi CHANGELOG v46; fix (bump payloadVersion +
  rebuild + E2E) rinviato a v47. OTA comunque solo-controllo di default.
- **Trim v43/v44**: Release GitHub ridotte a sola-netinstall (rimossi i 9+9 `*.iso.part-*`) DOPO aver verificato che
  Internet Archive conserva la ISO completa con **SHA-256 identico al manifest** (v43 `612cd789…`, v44 `aa9178c2…`,
  dimensioni esatte). `SHA256SUMS.txt` ripulito, URL IA aggiunti al manifest. Nessun dato perso.
- **VM 9002**: spenta/libera. **PC fisico HP 255 G8**: test rinviato come post-rilascio (`docs/PHYSICAL_PC_TEST.md`).

**v46 pronta al rilascio: entrambe le E2E su VM 9002 (100% offline) sono PASS, `FAILS=0`.**

- **E2E raw** `_v46.img` (usb-storage, Secure Boot 2023k): PASS — conv. 3348 s, `LicenseStatus=1`, `--verify` DevUser
  **86/0/0**, App **25/25**, Heronite=1, pin barra=1, scrivania pulita, Upscayl/Vulkan 18,3 s, RAM a riposo ~917 MB.
- **E2E netinstall** `_v46_net.iso` (mirror LAN v46): PASS — conv. 3312 s, `LicenseStatus=1`, `--verify` DevUser
  **86/0/0**, App **25/25**, Heronite=1, CWNET rimossa (C: 39,9/40 GB).
- **Bug netinstall risolto**: la ISO netinstall portava `mirror.txt` fermo a `/v45` → `netget` scaricava il manifest
  v45 (426 file, senza Heronite) → App Store falliva (`24/25 BAD=[heronite]`). Fix: `build-netinstall.sh` versiona
  gli URL del mirror a `$VER` (+ guardia grep); `mirror.txt` a v46. Causa trovata con diagnosi reale (log `netget`
  sulla VM: `manifest: 426 file`), non a tentativi.
- **Hash reali** (in `releases/manifest.json`): iso `12c0fee1…` (7 691 220 992 B), raw `4fa0e1f8…` (8 031 043 584 B),
  net `bc8ee240…` (841 216 000 B), net-usb `a8bab4ca…`, mirror v46 427 file / 6 793 655 265 B.
- **Audit reali**: System32 3,14 GB / WinSxS 6,76 GB (`docs/SYSTEM32_AUDIT.md`); top processi a riposo
  (`docs/IDLE_PROCESSES.md`): usato 1095 MB @12 min / 68 proc / 65 svc (coda servicing), smooth 9,5 MB.
- **WSearch**: provato `-DisableOnly` su VM — il servizio è già Disabled nell'immagine; la rinomina degli exe
  fallisce come admin (TrustedInstaller). **Resta opt-in**, non cablato nel first-boot (regola owner).
- **Rinviato a v47 (documentato, non fatto)**: integrazione Camera/Orologio/Registratore (pacchetti scaricati e
  verificati, `docs/STORE.md`); shim COM WezTerm; porting Rust-first del runtime; extra Tiny11; tagli System32/lingue.
  Entrambe le E2E sono verdi senza questi: si rilascia v46 stabile.
- **Restano (post-rilascio)**: test su PC fisico HP 255 G8 (`docs/PHYSICAL_PC_TEST.md`); in v47, bump `payloadVersion`
  + rebuild + E2E per riallineare `updates-stable`; voci «Rinviato a v47» qui sopra.

## 0. Rilascio e immagini
- [ ] v45 chiusa da p29 (tag v45, E2E raw/iso/net, manifest); poi mergiare `v46` in `main`
- [ ] Build v46: `raw` `.img`, `iso` ISO9660, `net` netinstall (3 immagini, come v45)
- [ ] **GitHub: nella release della versione va SOLO la netinstall** (`CachyWin-v46-net.iso` + `SHA256SUMS.txt` +
      `download-release.sh`); il mirror `netinstall-v46` resta la sorgente della netinstall stessa; raw/ISO completi
      vanno pubblicati fuori da GitHub (Internet Archive) e restano in `releases/manifest.json`
- [ ] `releases/manifest.json` (3 voci, SHA-256, metriche), changelog (x3), README aggiornato
- [ ] CI verde; tag v46; push origin + mirror + GitHub main (cherry-pick su `gh/main`, mai `wsl.msi`)
- [ ] E2E v46 su VM 9002: ISO completa + netinstall PASS (`FAILS=0`, `LicenseStatus=1`, `orbit --verify` FAIL=0,
      self-heal e maintenance scrivono i JSON), raw smoke
- [ ] Pronto per PC fisico: `docs/PHYSICAL_PC_TEST.md` aggiornato, USB RAW 32 GB / Ventoy, backup, driver AMD

## 1. Gia' implementato (prep v46 sul branch `v46`)
- [x] `CachyWin-SystemSlim.ps1` + `docs/SYSTEM_SLIM.md`: Reserved Storage off, UI native ridondanti nascoste
      (`resmon`, `perfmon`, `perfmon.msc`, `taskschd.msc`, `WF.msc`, `firewall.cpl`, `cleanmgr`), DriverStore doppi
      vecchi, cache LCU/WinSxS/log/WER/dump, `ResetBase` periodico; richiamato da finalize/self-heal/maintenance
- [x] `CachyWin-MemoryProfile.ps1`: `Spooler` attivo (Automatic Delayed), `SysMain` Automatic,
      `wscsvc` + `SecurityHealthService` disabilitati/fermati
- [x] `V36-AutoSetup.ps1` + `CachyWin-SelfHeal.ps1`: `AutoGameModeEnabled=1` (statico), Automatic Maintenance off,
      WER off, `WaitToKillServiceTimeout=2000`, `ClearPageFileAtShutdown=0`
- [x] `CachyWin-System32Audit.ps1`: inventario read-only (file/cartelle piu' grandi, duplicati, DriverStore, residui
      noti, UI nascoste, feature/capability/AppX) -> `system32-audit.json` + `system32-audit.md`
- [x] `scripts/github-release.sh`: default solo `net` (netinstall) nella release GitHub
- [x] `docs/IDLE_PROCESSES.md` aggiornato (top 60 reale da incollare appena la VM e' libera)

## 2. Applicazioni e UX (v46)
- [x] **Heronite v2.5.0 offline**: in `appstore-catalog.json` (`builtin`, `perUser`), Setup Inno per-utente
      (`%LOCALAPPDATA%\Programs\Heronite\heronite-rs.exe`, `/VERYSILENT`), SHA-256 `dc72bb90…` dal `SHA256SUMS`
      ufficiale (30.081.658 B). Voce Start dall'installer, pin barra Smooth, check `--verify` (user_scoped) + verify/e2e.
- [x] **Smooth**: `CachyWin-Smooth.ps1` semina `[bar] pins` (RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit +
      AUMID Impostazioni; path reali come id, stringhe TOML letterali) alla prima creazione; `-Pins` li riscrive.
      **Scrivania pulita** in `V36-AutoSetup.ps1` (solo `Dev`, `Backup`). Stamp/PrintScreen = Smooth (già impostato).
- [~] **Camera / Orologio / Registratore vocale**: pacchetti ufficiali **scaricati e verificati** con
      `node --use-system-ca scripts/fetch-store-msix.mjs` (da Windows; SHA-256 ancorato al catalogo pubblico) e messi
      in cache `/root/cachywin-apps/` (versioni/byte/SHA-256 reali in `docs/STORE.md`). **Integrazione rinviata alla
      fase VM**: dipendenze framework pesanti (WinUI 2.8, .NET Native 2.2, VCLibs 14.0 ×2, WindowsAppRuntime 1.5),
      in parte già presenti su 26100 (Screenbox/NanaZip). Prova reale: `Add-AppxProvisionedPackage` del principale
      sulla VM con i framework esistenti, aggiungendo come `parts` solo i mancanti; poi catalogo `install:msix` + voci
      Start + check. Niente hash inventati.
- [x] **ImageGlass**: valutata e **decisa** (vedi `docs/APPS.md`): restare su Oculante, non aggiungere ImageGlass in
      v46 (dipendenza .NET/WebView + doppione). Rivalutare in v47 solo come sostituto, con prova su VM/PC.
- [x] **Orbit 0.46.0**: nessuna pagina Task Scheduler (mai aggiunta); scorciatoie Windows Update / App predefinite
      (`ms-settings:`); Sicurezza senza Bitdefender/Sandboxie; ottimizzazioni gaming statiche (nessuna pagina/voce
      «Game Mode»; HAGS/MPO/GPU pref restano in Ottimizzazioni); GPU/Driver e Processi (Home) già presenti; check
      `--verify` SystemSlim/Heronite/pin/scrivania; bump 0.45→0.46; rebuild `orbit.exe`+`cachywin-control.exe` identici.
      (Camera/Clock/Recorder check + Rust-helpers check: da aggiungere quando le feature saranno pronte.)
- [ ] **WezTerm default terminal**: shim COM sperimentale Rust `cachywin-console-handoff`
      (`IConsoleHandOff`/`ITerminalHandoff`, CLSID in `HKCU\Console\%%Startup`). **Da fare + test VM obbligatorio**
      (rischio loop/regressioni: non abilitare di default finché non testato su VM 9002). Starship già in tutte le console.
- [ ] **Rust-first runtime**: portare in Orbit/cachywin-shell firewall (`INetFwPolicy2`), GPU/Vulkan/driver,
      preferenze GPU, tweak statici, lista processi, startup. **Da fare** (ampio; PowerShell resta per setup/DISM).
- [~] **Niente app opzionali/fallback**: Bitdefender/Sandboxie/simplewall rimossi (Orbit + SECURITY.md); Heronite
      incluso (niente Xbox/Steam opzionali). Sweep residui (grep payload + src): nessun riferimento vivo a
      Syncthing/Podman/Lively/Nilesoft/topbar/reshell/rust-explorer (solo cataloghi Scoop upstream e changelog storico).
      **Da decidere col proprietario** (zona grigia regola «niente doppioni»):
      - catalogo backup non primario: UrBackup, Hasleo, Veeam VBR docOnly — tenere (L1/L2) o togliere.
      - `photoview` (WinRust) è documentato come «visualizzatore di riserva» accanto a Oculante (vedi `docs/WINRUST.md`):
        è un fallback/doppione; valutare se non installarlo (come già `topbar`/`rust-explorer`).

## 3. Pulizia sistema e System32 (v46) - da fare (VM-dipendenti)
- [~] **WSearch**: scritto `CachyWin-WSearch.ps1` (reversibile, nel payload + build + verify + `docs/SERVICES.md`).
      Default sicuro `-DisableOnly` (servizio Disabled già di serie + rinomina SearchIndexer/SearchProtocolHost/
      SearchFilterHost, ripristinabile `-Restore`); percorso `-Remove` (DISM) **opt-in**. **Non cablato nel first-boot**:
      abilitare di default solo dopo e2e su VM 9002 (Impostazioni/UWP/Start/WU OK); se si rompe, lasciare spento.
- [ ] **System32 audit reale**: eseguire `CachyWin-System32Audit.ps1` sulla VM 9002 pulita, copiare il report in
      `docs/SYSTEM32_AUDIT.md` e rimuovere (con DISM/pacchetti + self-heal, mai `del` a caso in WinSxS) i residui
      sicuri emersi (candidati: MRT, edgehtml/mshtml legacy, IE, WMP, residui Search/Defender/Edge/OneDrive,
      capability/font/lingue non usate, driver inbox non necessari)
- [ ] **Reserved Storage / DriverStore / cache / log / UI** gia' in prep: test in E2E v46
- [ ] **Tiny11 utili**: hardware bypass setup (TPM/Secure Boot/RAM) se l'answer file non lo fa gia'; rimozione
      `sources\sxs`/payload NetFx3 se non serve; verificare `boot.wim`/payload ISO; niente WU/WinRE/WinSxS via
      (Tiny11 Core non fa per noi); NON togliere WOW64, .NET Desktop, driver stampa universali
- [ ] **Spooler attivo** (Automatic Delayed), **SysMain** Automatic, **Memory Compression** attiva: verificare in E2E
- [ ] **RAM a riposo < 1 GB**: catturare il top 60 reale su VM 9002 pulita e incollarlo in `docs/IDLE_PROCESSES.md`;
      valutare tagli solo con numeri (es. StartMenuExperienceHost/ShellExperienceHost/TextInputHost se presenti e
      non usati da Smooth; servizi per-utente inutili), senza rompere nulla

## 4. Configurazioni, dotfiles, residui (revisione completa)
- [x] **Dotfiles**: `dotfiles/README.md` allineato ai file reali in `appconfig/`; nessun riferimento stantio
      (niente topbar/reshell/Game Mode/Bitdefender/Syncthing/Lively/Nilesoft/Podman nei .ps1 di config, .toml, .lua, .yaml).
- [x] **Config app**: `CachyWin-AppConfig.ps1`/`CachyWin-Dotfiles.ps1`/`CachyWin-Theme.ps1` e `appconfig/*` controllati:
      nessun residuo di versioni passate. (Applicazione su install pulita: coperta da E2E su VM.)
- [x] **Residui**: grep ripulito — SECURITY.md (no Bitdefender/Sandboxie/simplewall), Orbit (no Game Mode/Bitdefender),
      GAMING.md, README (3 immagini, GitHub solo netinstall). `topbar/reshell` nei .ps1/.rs/.sh sono il codice che li
      *ritira*/verifica assenti (corretto). Syncthing nelle docs = opzione NAS lato utente, già fuori dall'ISO (corretto).
      Podman solo in audit/MasterPlan storici. Lively/Nilesoft solo in QUEUE/V46_PLAN (marcatori di task).
- [x] **README / docs**: README (Orbit 0.46, Heronite, scrivania pulita, GitHub=netinstall, immagini leggere),
      `CHANGELOG.md` + copia ISO (sezione v46), ROADMAP (sezione 12 v46), SECURITY.md, GAMING.md aggiornati.
      (Da aggiornare quando pronte: STORE/GPU_VULKAN/IDLE_PROCESSES/SYSTEM32_AUDIT con dati reali da VM.)
- [x] **Verify/E2E** (feature già pronte): `iso/verify-v36.sh` (SystemSlim, System32Audit, Heronite builtin+perUser,
      Set-SmoothPins, desktop pulito, niente Game Mode nel payload), `orbit --verify` (`audit.rs`: Heronite, pin,
      scrivania, SystemSlim), `scripts/e2e-test.sh` (scrivania pulita, Heronite/pin/SystemSlim). I check per
      shim COM / Rust helpers / WSearch / Camera-Clock-Recorder si aggiungono quando le feature esistono.
- [ ] **Physical PC**: checklist `docs/PHYSICAL_PC_TEST.md` (driver AMD, Vulkan/Upscayl, HAGS/MPO, multi-monitor,
      Wi-Fi/BT/stampante, anti-cheat, Veeam NAS, Secure Boot CA 2023, raw/ISO/net su USB 32 GB/Ventoy) — dopo E2E VM.

## 4b. Prima della build v46 (promemoria)
- [ ] **Rigenerare `components.json` sull'host** (l'hash di `orbit.exe` è cambiato con 0.46.0): push v46, poi su
      `/root/cachywin-v46dev` `git fetch+reset origin/v46; bash scripts/update-publish.sh index; commit+push`,
      quindi `git pull --ff-only` in `C:\cw46`. Senza questo `verify-v36.sh`/build falliscono (indice updater).

## 5. Idee / dopo v46
- ImageGlass (se non entra in v46), rimozione completa di altre capability/font, ulteriori servizi leaf in Rust solo
  con reverse engineering e test, reverse engineering di un servizio Windows leaf come proof-of-concept
- Ottimizzazioni future solo se misurate (niente tweak ciechi): StartMenuExperienceHost, per-user services,
  pagefile/standby list, `Spectre/Meltdown` (rischio sicurezza, opt-in)
