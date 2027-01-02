# Windows 11 IoT Enterprise LTSC 2024 â€” CachyWin Custom ISO Changelog (`v29` â†’ `v35`)

Documentazione tecnica completa delle modifiche, degli script, delle chiavi di registro e dei benchmark verificati end-to-end in ambiente Proxmox/KVM (VM `9002`, installazione 100% offline con `link_down=1` e zero interazioni manuali).

---
## v49 (2026-01-02) — Stampante PDF riparata, 62 MB di pool in meno nelle VM, Helium che si ripara da solo

Rilasciato il 2026-01-02 dal ramo `v49`. Tre immagini validate con installazione 100% offline su VM 9002: **E2E raw e netinstall PASS (FAILS=0)**, LicenseStatus=1, verify DevUser 90/0/0, Orbit 0.49.0. Convergenza 3333 s (raw) / 2967 s (net). "Microsoft Print to PDF" verificata in E2E (PDF 80.437 byte, zero eventi 359); nelle VM VirtIO il pool non paginato scende da 108 a 46 MB (circa 62 MB in meno, `HalD` da 67 a 6,5 MB), sui PC fisici resta invariata. Su GitHub e' pubblicata solo la netinstall (`CachyWin-v49-net.iso`). Tag `v49`. Orbit **0.49.0** (`4a1a386e`). Immagini: `_v49.iso` 7.636.754.432 B `5233e74d`, `_v49.img` 8.067.743.744 B `ee4a2c0d`, `_v49_net.iso` 843.161.600 B `7ef6dbf1`.

### «Microsoft Print to PDF»: errore 587 risolto

- **Causa**: nell'immagine Microsoft 26100.1742 il file `prnms009.inf` non corrisponde al suo catalogo firmato (INF della 26100.1, catalogo della 26100.1591).
  Windows rifiuta il driver con 0xE000024B, che l'evento 359 mostra come 587. Non dipende dal debloat (`docs/PRINT_TO_PDF.md`).
- **`CachyWin-PrintToPdf.ps1`** (nuovo): ricostruisce l'INF che il catalogo Microsoft si aspetta e lo installa con `pnputil`, a controlli di firma attivi.
  Lo chiamano finalizer, self-heal e manutenzione: si sistemano anche i PC aggiornati da v47/v48, senza riavvio.
- **Prova in VM**: stampante presente, PDF di 84.203 byte, nessun evento 359 dopo il riavvio dello spooler e della VM.

### RAM: trovato il tag `HalD`

- I 67 MB fissi di pool non paginato sono i **buffer di ricezione della scheda di rete VirtIO** (1024 da 64 KB). Esistono solo nelle VM KVM/Proxmox.
- **`CachyWin-MemoryProfile.ps1` 49.0** attiva l'opzione del driver «Mergeable Rx Buffers»: `HalD` da 67 a 6,5 MB, RAM usata a 5 minuti da **873 a 781 MB**
  (mediana di 3 avvii per parte; la base oscilla, il taglio certo sono i 62 MB di pool). Velocità di rete pari o migliore. **Sui PC fisici non cambia nulla** (`docs/RAM.md`).

### Helium

- **Si ripara da solo**: dopo un aggiornamento ufficiale il collegamento Start torna a `cachywin-helium.exe` 0.2.0 (`--cachywin-repair` all'accesso e a
  ogni avvio, `CachyWin-Helium.ps1 -Setup` in self-heal). Orbit: controllo `heliumRepair`.
- **Ricerca motori 2026** in `docs/BROWSER.md`: V8 e Blink non si sostituiscono senza riscrivere il browser; resta Helium ufficiale.
- **Fork `daubog44/helium-windows`**: build spostata su D: (la prima era fallita per C: pieno). Non ancora riprovata: GitHub rifiuta l'avvio delle Actions
  (`docs/HELIUM_BUILD.md`). Il canale `cachy` resta opzionale e vuoto.

### Documenti e verifiche

- `docs/APP_RAM.md` con `scripts/app-ram.ps1` (RAM delle app aperte), `docs/PHYSICAL_PC_TEST.md` (guida HP 255 G8), `docs/PRINT_TO_PDF.md`.
- Nuovi controlli: `verify-v36.sh`; E2E *v49 print to pdf* e *v49 virtio rx*; Orbit «Microsoft Print to PDF».

## v48 (2026-12-31) â€” RAM a riposo misurata, traccia Intel RST spenta, Helium leggero

Due filoni uniti nel ramo `v48`: misura reale della RAM a riposo con taglio Intel RST, e Helium con meno RAM e canale di
aggiornamento. Orbit **0.48.0**. Piano: `docs/V48_PLAN.md`.

Rilasciato il 2026-12-31 dal ramo `v48`. Tre immagini (raw USB, ISO9660, netinstall) validate con installazione 100% offline
su VM 9002: **E2E raw e netinstall PASS (FAILS=0)**, LicenseStatus=1, RAM a riposo **841 MB** con la sonda nativa (mediana
a 5 minuti su 3 avvii; 851 MB la v47), convergenza 3287 s (raw) / 3001 s (net). Su GitHub e' pubblicata solo la netinstall
(`CachyWin-v48-net.iso`). Tag `v48`. Orbit **0.48.0** (`bf08a6004f1581e75bfc9dc53208e684f85bd845628ded4795caf242f77969ff`). Immagini (dettagli in `releases/manifest.json`):
`_v48.iso` 7.636.645.888 B `f6ac296b`, `_v48.img` 8.067.743.744 B `a6a26322`, `_v48_net.iso` 843.053.056 B `cb50d3bd`.

### RAM a riposo e traccia Intel RST

- **Misura corretta**: i 932 MB della v47 comprendevano la sonda (`WmiPrvSE` + `powershell`). Con la sonda nativa la v47 usa **851 MB**
  a 5 minuti dall'avvio, desktop aperto (VM 9002 da 4 GB, mediana di 3 avvii).
- **`CachyWin-MemoryProfile.ps1` 48.0**: spegne la sessione di traccia `IntelRST`, che il driver Intel VMD della v47 avviava su ogni PC.
  Pool non paginato 118 -> 108 MB, RAM usata 851 -> **841 MB**. Il driver VMD resta. Non provato su un PC con VMD.
- **`control/cachywin-memprobe`** (nuovo, Rust, non e' nella ISO) e **`scripts/ram-probe.sh`**: totali, processi con i loro servizi, sessioni
  ETW, tag dei pool e pagine fisiche per uso, senza WMI ne' PowerShell.
- **Verifica**: `verify-v36.sh` controlla che il blocco sia nel profilo; nuovo controllo E2E *intel rst trace*.
- **Documenti**: `docs/RAM.md` e `docs/IDLE_PROCESSES.md` rifatti con i dati nuovi.

### Helium: meno RAM, canale di aggiornamento, build propria

- **`cachywin-helium.exe`** (nuovo, 141 KB, `control/cachywin-helium`): avvia Helium con una sola pagina nella cache avanti/indietro e, sui PC fino a 8 GB,
  al massimo 4 processi per le pagine. Ci passano link, file web, menu Start, pin di Smooth, Win+R e Alt+B.
- **Estensione `cachywin-tab-sleeper`** (nuova): scarica dopo 15 minuti le schede ferme. Restano sveglie quelle fissate, con audio, chiamate, notifiche consentite
  o testo non salvato. Caricata con `--load-extension`: la policy per installarla Ã¨ bloccata sui PC fuori da un dominio.
- **`CachyWin-Helium.ps1`** (nuovo): `-Setup`, `-Status`, `-Channel official|cachy`, `-Update`, `-Rollback`, con SHA-256 dal catalogo firmato
  `appconfig/helium-channel.json`. Predefinita resta la build ufficiale, che si aggiorna da sola.
- **`CachyWin-FileAssoc.ps1`**: http, https e file web vanno a `CachyWin.Helium`; chi ha scelto un altro browser non viene toccato.
- **`CachyWin-AppConfig.ps1`**: policy `DefaultBrowserSettingEnabled=0`, perchÃ© l'invito di Helium rimetterebbe la sua associazione senza flag.
- **`CachyWin-Smooth.ps1`, `glazewm-config.yaml`**: il pin usa l'identitÃ  di Helium e Alt+B il nuovo programma.
- **Fork `daubog44/helium-windows`**: tre patch, controllo giornaliero delle release, build x64 a fasi, prerelease `X.Y.Z.W-cachy.N`.
  Il canale `cachy` resta opzionale: la ISO v48 porta Helium ufficiale + launcher + estensione (`docs/HELIUM_BUILD.md`).
- **Verifiche**: nuovi controlli in `verify-v36.sh`, `scripts/e2e-test.sh` e Orbit (`audit.rs`: Â«Helium avviato con i flag per la memoriaÂ»);
  nuovi `scripts/test-helium.mjs`, `test-helium-install.ps1`, `helium-channel.py`.
- **Misure**: otto schede dopo la navigazione da 960 a 760 MB con la cache a 1 pagina, 517 con la configurazione dei PC fino a 8 GB (runner senza GPU, 5 giri).
  Otto schede ferme: da 607 a 561 MB, 384 dopo lo scarico. L'estensione costa 20-30 MB mentre Ã¨ sveglia (`docs/BROWSER.md`)

## v47 (2026-12-29) â€” Driver (pack + Intel VMD + Windows Update), Orbit 0.47, ricerca browser

Rilasciato il 2026-12-29 (p35, build/E2E/release) dal ramo `v47`. Tre immagini (raw USB, ISO9660, netinstall) costruite e
validate con installazione 100% offline su VM 9002: **E2E raw e netinstall PASS (FAILS=0)**, LicenseStatus=1, RAM a riposo
~932 MB, convergenza 3285 s (raw) / 3013 s (net). Su GitHub Ã¨ pubblicata solo la netinstall (`CachyWin-v47-net.iso`). Tag `v47`. Punti:

- **`CachyWin-Drivers.ps1`**: report dei dispositivi senza driver, delle schede di rete e dei pacchetti in `C:\Drivers_Extra`
  (`C:\ProgramData\CachyWin\drivers-last.json`); con `-Install` installa quelli che servono al PC, solo se firmati e per
  l'architettura giusta. Il finalizer lo esegue in sola lettura. Validato in E2E su VM 9002 (raw e netinstall): report
  `drivers-last.json` presente, `DriversExtra.log` senza errori (FAILED=0), nessuna scheda di rete senza driver (NETMISSING=0).
- **`iso/drivers-pack.json`** e **`scripts/fetch-drivers.sh`**: 10 pacchetti dal Microsoft Update Catalog con SHA-256 (Intel VMD, I226, I219,
  MediaTek MT7921/7922, Realtek 8852BE/8851BE/8852CE/8922AE, Qualcomm WCN785x, Marvell AQC).
- **Documentazione corretta**: la ISO contiene 6 pacchetti fisici e 14 VirtIO, non il solo NetKVM; due cartelle Qualcomm "WiFi" contengono
  solo Bluetooth. Nuovi `docs/DRIVERS.md`, `ARM64.md`, `RAM.md`, `LIBERNT.md`, `FEATURES.md`, `V47_PLAN.md`.
- **Driver da Windows Update**: tolta l'esclusione (`ExcludeWUDriversInQualityUpdates=0`, `SearchOrderConfig=1`) in AutoSetup, SelfHeal e
  LGPO. `CachyWin-GpuVulkan.ps1` e Orbit non cercano, installano o ripristinano piu' i driver: lo fanno Windows Update e Gestione dispositivi.
- **`CachyWin-SystemSlim.ps1`, bug corretto**: toglieva come "doppioni vecchi" driver di chip diversi con lo stesso nome INF
  (`qcwlan64.inf`: WCN685x e WCN785x). Ora servono anche hardware ID identici; se l'INF non si legge, il pacchetto resta.
- **`iso/driver-pack.sh`**: la build mette LAN e Wi-Fi del pack in `Drivers_Extra`, toglie i `.pdb`, rinomina le due cartelle
  Qualcomm solo Bluetooth e porta Intel VMD in WinPE (`drvload` in `prep.cmd`, `DriverPaths` nell'answer file). Provato su copie di
  `Drivers_Extra` e `boot.wim` della v46; **mai avviato**, ne' in VM ne' su un PC con VMD.
- **Vulkan**: loader e lavapipe si attivano solo se i file hanno gli SHA-256 del catalogo (`pinned`).
- **Orbit 0.47.0**: pagina GPU con *Apri Windows Update* e i dispositivi senza driver; `--verify` avvisa se una scheda di rete e' senza driver.

### Browser: ricerca e misure della RAM di Helium

- **Nuovo `docs/BROWSER.md`**: policy e flag di Helium, Slimium, possibilitÃ  di sostituire V8 o Blink, costo di una build propria, piano v47/v48.
- **Misure reali** su Helium 0.23.4.1 (otto schede locali, tre giri): scaricare le schede in secondo piano toglie 180-217 MB su circa 650. I flag
  provati stanno nel rumore o costano troppo (`--disable-gpu`, `--renderer-process-limit=4`).
- **Nessuna policy o flag nuovi**: Memory Saver al massimo e niente processi in background erano giÃ  attivi, e il precaricamento Ã¨ giÃ  spento
  nel codice di Helium. `helium-initial_preferences.json` riverificato: 13 preferenze su 13 applicate.
- **Nuovo `scripts/bench-helium-ram.mjs`** (non incluso nella ISO) per ripetere le misure con un profilo temporaneo.
- **Secondo giro sulla RAM di Helium**: a pagina vuota usa circa 250 MB a regime (i 352 erano 3 secondi dopo l'avvio). La cache avanti/indietro Ã¨
  la voce piÃ¹ pesante durante la navigazione: 970 MB con otto schede, 766 con una sola pagina in cache.
- **`docs/helium-patches/`**: tre patch proposte per il sorgente di Helium (scarico delle schede dopo 15 minuti, cache avanti/indietro ridotta, meno
  processi con 8 GB di RAM o meno). Verificate solo come applicabili a Chromium 159, non compilate e non incluse nella ISO.
- **Scartati dopo le prove**: `--in-process-gpu` (un crash della grafica chiude il browser), limiti all'heap di V8 (le pagine pesanti muoiono),
  `--enable-low-end-device-mode`. Configurazione di Helium invariata: nessuna policy per Windows regola queste voci.
- Da provare in VM: `TotalMemoryLimitMb` sui PC con poca RAM.

## v46 (2026-12-29) â€” Heronite, barra Smooth con pin, desktop pulito, SystemSlim, Orbit senza Game Mode

Rilasciato il 2026-12-29 (p30) dal ramo `v46`. Regole: nessuna app opzionale/fallback/doppione (ogni app
nominata Ã¨ inclusa, predefinita, usata); nessun antivirus di terze parti (Bitdefender non esiste); nessun
riferimento a Â«Game ModeÂ» (Ã¨ solo un'ottimizzazione statica sempre attiva); RAM a riposo < 1 GB; Spooler
attivo (Automatic Delayed Start), SysMain e Memory Compression invariati; ISO universale. **Tre immagini**
(raw USB, ISO9660, netinstall) costruite e validate con installazione 100% offline su VM 9002, **entrambe le
E2E PASS (FAILS=0)**; su GitHub Ã¨ pubblicata solo la netinstall (`CachyWin-v46-net.iso`). Tag `v46`. Punti:

- **SystemSlim** (`iso/assets/windows/CachyWin-SystemSlim.ps1`, `docs/SYSTEM_SLIM.md`): Reserved Storage off
  (`DISM /Set-ReservedStorageState /State:Disabled`, ~7 GB su C:, 0 MB RAM), UI native ridondanti nascoste
  (rinominate `*.disabled` in System32: `resmon`, `perfmon(.exe/.msc)`, `taskschd.msc`, `wf.msc`,
  `firewall.cpl` anche in SysWOW64, `cleanmgr`), DriverStore doppi vecchi (solo manutenzione), cache
  LCU/WinSxS/log/WER/dump, `ResetBase` periodico. Richiamato da PostBootFinalize (first boot), SelfHeal
  (`-UiOnly`) e Maintenance. Stato in `C:\ProgramData\CachyWin\system-slim-last.json`.
- **MemoryProfile**: `Spooler` resta attivo (Automatic Delayed Start, mai on-demand); `SysMain` Automatic
  (Memory Compression + Page Combining invariati); `wscsvc` e `SecurityHealthService` disattivati.
- **Ottimizzazioni gaming statiche** (in `V36-AutoSetup.ps1` + reasserite da `CachyWin-SelfHeal.ps1`):
  `AutoGameModeEnabled=1`/`AllowAutoGameMode=1`, Game DVR off, Automatic Maintenance off
  (`MaintenanceDisabled=1`), WER off (registro + policy), `WaitToKillServiceTimeout=2000`,
  `ClearPageFileAtShutdown=0`. Sempre attive, senza alcun interruttore o watcher.
- **Heronite 2.5.0** (`RafaelGoulartB/Heronite`, GPL-3.0, Rust/GPUI): unica app gaming, inclusa offline nel
  catalogo (`appstore-catalog.json`, `builtin`, `perUser`). Installer Inno per-utente in
  `%LOCALAPPDATA%\Programs\Heronite\heronite-rs.exe` (`/VERYSILENT /SUPPRESSMSGBOXES /NORESTART`), voce
  Start creata dall'installer, SHA-256 dal `SHA256SUMS` ufficiale (`dc72bb90â€¦`, 30.081.658 B). Niente
  Xbox/Steam opzionali.
- **Barra Smooth con pin** (`CachyWin-Smooth.ps1`): alla prima creazione del `config.toml` scrive
  `[bar] pins` con RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit (percorsi reali come id â€” Smooth 0.5.0
  accetta un path con `:\`) e l'AUMID delle Impostazioni di Windows. `-Pins` li riscrive. Stringhe TOML
  letterali (apici singoli) per i backslash di Windows.
- **Desktop pulito** (`V36-AutoSetup.ps1`): le scorciatoie delle app non vanno piÃ¹ sul desktop (restano nel
  menu Start e nei pin della barra); sul desktop restano solo `Dev` e `Backup` (con lo sfondo). Stamp/PrintScreen
  resta la cattura di Smooth (`PrintScreenKeyForSnippingEnabled=0`, Strumento di cattura rimosso).
- **Orbit 0.46.0**:
  - Rimossa la pagina Â«GiochiÂ» e le voci Â«ModalitÃ  giocoÂ»/Â«Registrazione in backgroundÂ»; zero riferimenti a
    Â«Game ModeÂ». Preferenza GPU, HAGS e MPO restano in *Ottimizzazioni*.
  - *Sicurezza*: tolte le voci Bitdefender e Sandboxie/simplewall. CachyWin non include nÃ© consiglia alcun
    antivirus di terze parti (Defender assente per scelta). `docs/SECURITY.md` aggiornato.
  - *Aggiornamenti*: scorciatoie a Windows Update e App predefinite (`ms-settings:`), gestite da Windows.
  - `--verify`: nuovi controlli **Heronite** (per-utente), **pin della barra Smooth**, **scrivania pulita**,
    **SystemSlim** (Reserved Storage off, UI native nascoste, `system-slim-last.json`). `CatalogItem.perUser`
    esclude le app per-utente dal controllo Â«App incluseÂ» di macchina (verifica come SYSTEM/QGA).
  - Rebuild `orbit.exe` + `cachywin-control.exe` identici (SHA-256 `dfe1b71fâ€¦`), `Cargo.toml` 0.45.0 â†’ 0.46.0.
- **System32 audit** (`CachyWin-System32Audit.ps1`): inventario read-only (file/cartelle piÃ¹ grandi, duplicati
  SHA-256, DriverStore, residui noti, UI nascoste, feature/capability/AppX) â†’ `system32-audit.json`/`.md`, da
  eseguire su VM 9002 pulita e copiare in `docs/SYSTEM32_AUDIT.md`.
- **WinRust senza `photoview`**: tolto il visualizzatore immagini di riserva (doppione di Oculante, il visore
  predefinito): niente app di riserva. `CachyWin-WinRust.ps1` non lo installa piÃ¹ e disinstalla un eventuale
  residuo da immagini precedenti; `orbit --verify` non lo conta piÃ¹ tra i componenti WinRust attesi (vedi
  `docs/WINRUST.md`). Le alternative backup non primarie (UrBackup/Hasleo/Veeam VBR) restano solo in
  documentazione/catalogo, **non** installate nell'ISO.
- **WSearch slimming** (`CachyWin-WSearch.ps1`): strumento reversibile nel payload, **non cablato nel
  first-boot** e **resta opt-in** (deciso dopo prova reale su VM 9002). Provato `-DisableOnly`: mette/lascia il
  servizio `WSearch` **Disabled** (giÃ  di serie nell'immagine) â€” questo Ã¨ l'effetto utile; la rinomina opzionale di
  `SearchIndexer/SearchProtocolHost/SearchFilterHost` in `*.disabled` **fallisce come semplice amministratore**
  (`Access denied`: in System32 sono di proprietÃ  di TrustedInstaller, servirebbe `takeown`/`icacls`), perciÃ² per
  ora non si esegue e si annota nel log/`wsearch-last.json`. Percorso `-Remove` (DISM) resta opt-in. Siccome il
  servizio Ã¨ giÃ  disattivato dall'immagine, non c'Ã¨ guadagno a cablarlo nel first-boot. Vedi `docs/SERVICES.md`.
- **Fix netinstall: `mirror.txt` versionato** (`iso/build-netinstall.sh`, `iso/netinstall/mirror.txt`): il template
  `mirror.txt` era fermo a `/v45`, copiato invariato nella ISO netinstall; `netget` scaricava cosÃ¬ il **manifest v45
  (426 file, senza Heronite)** invece di v46, e `Heronite-Setup-x86_64.exe` non veniva messo in `C:\Installers\Apps`
  â†’ l'App Store falliva (`APPS=24/25 BAD=[heronite]`). Ora la build riscrive sempre l'ultimo segmento `/vNN` degli
  URL `http://` del mirror a `$VER` (con guardia `grep`), cosÃ¬ la versione del mirror combacia con quella della build.
  Confermato dai log di `netget` sulla VM (`manifest: 426 file` â†’ dopo il fix `25/25`, Heronite presente).
- **System32 audit eseguito** (reale, QGA su VM 9002 netinstall v46): System32 3,14 GB / 14 399 file, WinSxS 6,76 GB;
  candidati (MUI lingue non usate, `migwiz`, `IME`, `F12`, legacy `edgehtml/mshtml`) **elencati ma non rimossi in v46**
  (la rimozione richiede un ciclo build+`--verify`+e2e dedicato, regola 3 â€” rinviata a v47). Dettaglio in
  `docs/SYSTEM32_AUDIT.md`; top processi a riposo reali in `docs/IDLE_PROCESSES.md`.
- **Camera / Orologio / Registratore vocale**: pacchetti ufficiali Store **scaricati e verificati** (SHA-256 del
  catalogo, `docs/STORE.md`) ma **non integrati in v46** (dipendenze framework multiple; integrazione+E2E rinviate a
  v47 per non rischiare regressioni a ridosso del rilascio). Nessun hash inventato.
- **Build + E2E v46 (VM 9002, 100% offline)**: entrambe le immagini **PASS**, `FAILS=0`. **raw `_v46.img`** (usb-storage,
  Secure Boot 2023k): convergenza 3348 s, `LicenseStatus=1`, `--verify` DevUser PASS=86 FAIL=0, App 25/25, Heronite=1,
  pin barra=1, scrivania pulita, Upscayl/Vulkan OK, RAM a riposo ~917 MB. **netinstall `_v46_net.iso`** (mirror LAN v46):
  convergenza 3312 s, `LicenseStatus=1`, `--verify` DevUser PASS=86 FAIL=0, App 25/25, Heronite=1, CWNET rimossa, C: 39,9 GB.
- **Release GitHub = solo netinstall** (`scripts/github-release.sh`, default `ORDER=(net)`): nella Release della
  versione vanno solo `CachyWin-v46-net.iso` + `SHA256SUMS.txt` + `download-release.sh`; raw `.img` e ISO9660
  completi restano fuori da GitHub (Internet Archive) e in `releases/manifest.json`.
- **Trim delle Release GitHub v43/v44 a sola netinstall**: rimossi gli asset `CachyWin-v4{3,4}.iso.part-*`
  (ISO9660 completa ~17,6 GB, 9 parti ciascuna) dalle Release GitHub v43 e v44, dopo aver **verificato** che
  Internet Archive ne conserva la copia completa con **SHA-256 identico al manifest** (v43 `612cd789â€¦`, v44
  `aa9178c2â€¦`; dimensioni esatte). `SHA256SUMS.txt` delle due Release ripulito dalle righe `part-*` (restano
  la riga dell'ISO intera e della netinstall); aggiunti al `releases/manifest.json` gli URL Internet Archive
  della ISO completa (`archive.org/download/cachywin-v4{3,4}/â€¦`). Nessun dato perso: la netinstall resta su
  GitHub, la ISO completa su Internet Archive.
- **Canale `updates-stable` NON ripubblicato in v46 (per coerenza)**: il canale OTA Ã¨ fermo ai componenti
  v44 (0.44.2) â€” anche v45 non l'aveva ripubblicato. In v46 `orbit`/`cachywin-control` salgono a 0.46.0 (bump
  da `Cargo.toml`), ma i componenti versionati da `payloadVersion` (scripts, appconfig, appstore-catalog con
  contenuto cambiato in v45/v46) restano **0.44.2**: ripubblicare ora creerebbe asset con **stessa versione ma
  hash diverso** (collisione), quindi **non coerente**. La ISO/netinstall v46 restano complete; il canale OTA Ã¨
  solo di supporto e di default **solo-controllo** (auto-apply opt-in). Fix corretto rinviato: bump di
  `payloadVersion`, rigenerazione di `components.json` e **rebuild + nuova E2E** cosÃ¬ che il `components.json`
  nell'immagine combaci col canale (v47). Nessun dato errato pubblicato.
- **Fix CI (secret scan)**: `.github/workflows/ci.yml` usa `git grep -nIE` (aggiunto `-I`) cosÃ¬ da **saltare i file
  binari**. Da v45 il binario legittimo `iso/assets/windows/bin/aria2c.exe` faceva match casuale sui pattern e la CI
  falliva a ogni push su `main` (falso positivo: i pattern dei segreti sono testuali). Nessun segreto reale nel repo.
- **Rinviato a v47 (documentato, non fatto in v46)**: integrazione Camera/Orologio/Registratore; shim COM WezTerm
  (`cachywin-console-handoff`); porting Rust-first del runtime; extra Tiny11; tagli System32/lingue. Entrambe le E2E
  sono verdi senza questi: si rilascia v46 stabile e si riprendono in v47.

---
## v45 (2026-12-29) â€” immagini piÃ¹ leggere, aria2, sicurezza/gaming/driver in Orbit, Scoop

**Tre immagini** costruite e provate con installazione pulita 100% offline su VM 9002 (regole 4 e 5), senza doppio payload (`ISO_APPEND=0`, `install.esd` solido LZMS unico): **raw USB** (`_v45.img`, GPT+FAT32), **ISO9660** universale (UEFI+BIOS) e **netinstall** (mirror LAN v45 Ed25519). Tutte con l'helper di licenza offline del proprietario (**LicenseStatus=1**) e `orbit --verify` DevUser **80 controlli su 80** (FAIL=0). Orbit **0.45.0**, cachywin-shell **0.4.2**. **Su GitHub Ã¨ pubblicata solo la netinstall** (`CachyWin-v45-net.iso`) piÃ¹ il mirror `netinstall-v45`; le immagini complete **raw** e **ISO** sono pubblicate fuori da GitHub (Internet Archive / host) e con hash reali in `releases/manifest.json`. Le misure E2E reali per variante sono nel manifest e nella riga Â«Esiti E2EÂ» in fondo a questa sezione. Tag `v45`; `mirror.txt`â†’`/v45`.

Punti completati:

- **aria2 1.37.0** (`iso/assets/windows/bin/aria2c.exe`, GPL-2.0+, SHA-256 `be2099c2â€¦`, binario ufficiale win-64bit-build1):
  download multi-connessione con verifica SHA-256 integrata. `scripts/download-release.sh` lo usa (`-x8 -s8 -k1M -c
  --checksum=sha-256=â€¦`) con ripiego su `curl`; l'updater di Orbit (`update.rs`) lo usa per i binari dei componenti
  (> 256 KiB) con ripiego su `curl.exe`. Nuova variante `raw` in `download-release.sh` per l'immagine `.img`. Build e
  `verify-v36.sh` controllano presenza e SHA-256 del binario ufficiale. Provato su Windows: `aria2 version 1.37.0`,
  download reale di un asset della Release v44 con `--checksum` â†’ OK.
- **Orbit â€” pagina Giochi** (`Tab::Gaming`): *ModalitÃ  gioco* (`AutoGameModeEnabled`), *Registrazione in
  background* (Game DVR: `GameDVR_Enabled` + `AppCaptureEnabled` + criterio `AllowGameDVR`), e le voci
  *scheda piÃ¹ potente*/HAGS/MPO raccolte qui. Launcher **Heronite** documentato (scaricabile da UniGetUI,
  non incluso: nessun hash inventato), librerie VC++/DirectX via UniGetUI, note Xbox/Game Pass. Niente
  HVCI off, timer kernel, TCP o Spectre. `docs/GAMING.md`.
- **Driver auto-update con rilevazione** (`CachyWin-GpuVulkan.ps1`, pagina GPU di Orbit): rilevazione
  GPU/PCI (VEN_ AMD/NVIDIA/Intel) giÃ  presente; aggiunti **backup** (`-BackupDrivers`, pnputil
  /export-driver in `driver-backup\<data>`, fatto in automatico prima di installare), **ripristino**
  (`-RollbackDriver`, pnputil /delete-driver /uninstall dell'ultimo driver video di terze parti via
  `Win32_PnPSignedDriver`), e **OEM HP** (sui PC HP `-OpenDriver` apre la pagina SoftPaq di HP). Ordine
  Windows Update â†’ OEM â†’ vendor, mai silenzioso/forzato. Orbit: pulsanti *Backup driver* e *Ripristina il
  precedente*. `docs/GPU_VULKAN.md`. Da provare su HP 255 G8 reale (su VM 9002 niente GPU vera).
- **Sicurezza + Orbit pagina Sicurezza** (`Tab::Security`): motore firewall di Windows (`MpsSvc`/`BFE`) con
  GUI moderna via **INetFwPolicy2** (`CachyWin-Firewall.ps1`): stato firewall per profilo, accendi/spegni,
  *permetti un programma* (regola Â«CachyWinÂ»), stato antivirus (Defender assente), Secure Boot, VBS.
  **Bitdefender Free** facoltativo da UniGetUI/sito (nessun hash inventato); Sandboxie-Plus/simplewall come
  opzioni esperte. `docs/SECURITY.md`. Script provato su Windows (`-Status` exit 0, JSON valido). Build e
  `verify-v36.sh` controllano lo script e l'uso di INetFwPolicy2.
- **Scoop offline, per utente** (`CachyWin-Scoop.ps1`): bundle Scoop core + bucket `main`/`extras`
  (`iso/assets/windows/scoop/*.zip`, istantanea con SHA-256) estratto in `%USERPROFILE%\scoop` al primo
  accesso, senza amministratore; aggiunto il PATH; UniGetUI lo riconosce. `-Install`/`-Status`, ripiego
  online se il bundle manca. Installato da V36-AutoSetup; build/verify controllano script e bundle.
  `docs/STORE.md` (incl. Chocolatey/PSGallery opzionali, msstore senza Store). Provato su Windows: sintassi
  ok, `-Status` exit 0, estrazione del bucket main â†’ 1808 manifest. L'E2E su VM 9002 copre il bundle nel
  payload (catalog apps 24/24); search/install/remove completo da verificare con un bucket aggiornato.
- **Immagini piÃ¹ leggere â€” niente doppio payload** (`iso/build-v36.sh`, `iso/verify-v36.sh`,
  `scripts/download-release.sh`): flag `ISO_APPEND=0` costruisce una **ISO9660 pulita** senza la FAT32 appesa
  (da ~17,5 a ~8,6 GB), avviabile UEFI (El Torito `efisys`) e BIOS (`etfsboot`) su VM/DVD/Ventoy/Rufus;
  l'immagine per chiavetta Ã¨ il file **raw `_vNN.img`** (GPT+FAT32, payload unico). Terza variante `raw` in
  `download-release.sh`; verify adattato (ISO9660 + FAT32 dalla raw). **install.esd solid** misurato
  (`wimlib export --solid` sul WIM golden: 5,25 GiB LZX â†’ **4,09 GiB** LZMS, âˆ’22 %); helper `iso/make-esd.sh`
  e piano/budget in `docs/IMAGES.md`. **ESD universale misurato** sulla base (`iso/make-esd.sh`): **2.994.671.626 B
  (2,79 GiB)** LZMS (< 4 GiB) â†’ **un unico `install.esd`** sia nella ISO9660 sia nella FAT32 della raw. Immagini
  reali: raw `_v45.img` 8,00 GB, ISO9660 `_v45.iso` 7,66 GB, netinstall `_v45_net.iso` 0,84 GB.
- **Processi a riposo** (Orbit *Avvio e servizi*): nuova sezione *Programmi che usano piÃ¹ memoria adesso*
  (top 20 per memoria privata, istanze, CPU totale, via `Get-Process` raggruppato). `docs/IDLE_PROCESSES.md`
  con i totali v44 (RAM ~961 MB, ~61 proc/60 svc), i processi di architettura, i candidati a tagli servizi
  (SysMain/Spooler/WebView2/DiagTrackâ€¦) **senza** toccare BFE/RPC/CryptSvc/AppXSvc/WU/WinRE/pagefile/Memory
  Compression, e la raccomandazione sulle alternative native (PDFgear/Oculante/Screenbox/WinRust: non
  duplicare). Top 60 autorevole e prove dei tagli servizi: rinviati alla v46 (p30).
- **Chiusura v45** (p28): **Orbit 0.45.0** (`Cargo.toml`), binario ricompilato e copiato identico in
  `iso/assets/tools/orbit.exe` e `iso/assets/tools/cachywin-control.exe` (SHA-256 `56062678â€¦`);
  `components.json` rigenerato (`scripts/update-publish.sh index`) con la nuova versione/hash; README
  (tre immagini raw/iso/net, pagine Sicurezza/Giochi), `docs/ROADMAP.md` (Â§11 v45) e
  `docs/BASELINE_VS_STANDARD.md` aggiornati. `cargo test --release` verde (23/23).
- **Build, E2E e Release** (p31): i tre artefatti costruiti (`_v45.img`/`_v45.iso`/`_v45_net.iso` + mirror
  LAN v45), ESD universale misurato (2,79 GiB), E2E su VM 9002 **raw** (media usb-storage, Secure Boot CA
  2023k) **PASS** e **netinstall** (mirror LAN v45) **PASS** (entrambi FAILS=0, LicenseStatus=1). Poi
  manifest (hash reali), tag `v45` e Release (GitHub: solo netinstall + mirror `netinstall-v45`; raw/ISO
  complete fuori da GitHub). **Limite ambiente OVMF documentato**: l'E2E della ISO9660 avviata da CD non
  converge perchÃ©, con molti reboot da CD, la NVRAM dell'efidisk OVMF si corrompe (anti-loop) e la VM
  riavvia dal CD invece che dal disco installato; con efidisk fresco (CD staccato dopo l'apply) l'OS
  installato dalla ISO avvia regolarmente (verificato da p29). Il payload/ESD Ã¨ byte-identico alla raw
  (E2E PASS) ed Ã¨ validato anche dalla netinstall (PASS): Ã¨ un limite dell'ambiente, non della ISO.

**Esiti E2E (VM 9002, installazione pulita 100% offline, regola 4)** â€” **raw** (`_v45.img`, media usb-storage, Secure Boot CA 2023k) e **netinstall** (`_v45_net.iso` + mirror LAN v45 Ed25519) entrambe `E2E_RESULT=PASS` (FAILS=0), `LicenseStatus=1`, `orbit --verify` DevUser **80/0/0** (SYSTEM 71/6/3, HKCU per design), *session shell* Smooth (no Explorer, no barra WinRust), *catalog apps* 24/24, *dev tools* (Claude Code 2.1.358, RTK, gh, Vulkan, Pandoc, WSL idle), *upscayl* Vulkan (raw 22,9 s / net 19,4 s), updater (indice 9), icone desktop, reboot-persist. Convergenza raw 3330 s / net 3013 s; maintenance ok (raw 399,1 s/2351,8 MB, net 354,5 s/2058,5 MB, drift 0); self-heal ok 15/15. La **ISO9660** porta lo stesso `install.esd`/payload della raw: validata per proxy (raw+net PASS) e per boot da efidisk fresco (p29); vedi la nota sul limite OVMF qui sopra e in `releases/manifest.json`.

---
## v44 (2026-12-28) - una sola shell, programmi grafici sulla scheda piÃ¹ potente, Starship ovunque

Due immagini costruite e provate con installazione pulita 100% offline su VM 9002 (regole 4 e 5): **ISO completa universale** e **netinstall** (mirror LAN v44 Ed25519), entrambe con l'helper di licenza offline del proprietario (**LicenseStatus=1**) e `orbit --verify` DevUser **80 controlli su 80** (FAIL=0). Niente golden nÃ© USB pubblicati: la Release porta solo la ISO completa e la netinstall. Orbit **0.44.2**, cachywin-shell **0.4.2**. Le misure E2E reali per variante sono in `releases/manifest.json` e nella riga Â«Esiti E2EÂ» in fondo a questa sezione. Tag `v44`; `mirror.txt`â†’`/v44`.

- **Una sola shell**: Smooth con `cachywin-shell`. Tolti i modi `explore` e `rollback` e la barra di WinRust, che `-Install` disinstalla se la
  trova. Explorer si apre da solo se Smooth non parte.
- **Syncthing tolto** da catalogo, Orbit, controlli e firewall. Le guide spiegano come tenere codice e note su un NAS (`docs/DEV_NAS.md`,
  `docs/NOTES.md`); passi non provati con un NAS vero.
- **GPU**: `CachyWin-GpuVulkan.ps1 -Preference on|off` assegna la scheda piÃ¹ potente ai programmi grafici. Attiva dal primo avvio, si spegne da
  Orbit, *Ottimizzazioni*. Le scelte giÃ  fatte dall'utente restano. Serve solo con due schede: il guadagno non Ã¨ misurato.
- **Starship** in ogni console interattiva; `CACHYWIN_STARSHIP=0` lo spegne. Primo prompt: da 1308 a 1800 ms (mediane di 10 aperture).
  Mostra anche utente (da amministratore o in SSH), rebase in corso e codice di errore.
- **Kernel**: nessun tweak nuovo. I candidati erano giÃ  applicati (tabella in `docs/BASELINE_VS_STANDARD.md`).
- **FluentInfo 1.26.10.0** (MIT) incluso: informazioni sui file audio e video. Pacchetto preso senza account dai server Microsoft con
  `scripts/fetch-store-msix.mjs`, SHA-256 uguale a quello del catalogo dello Store. Orbit non puÃ² riscaricarlo: i collegamenti scadono.
- **Pagefile**: confrontati quattro modi, resta quello dinamico (tabella in `docs/BASELINE_VS_STANDARD.md`).
- **Repository**: tolti il file `LICENSE` e la sezione sulla licenza del progetto; restano i crediti di terze parti.

**Esiti E2E (VM 9002, installazione pulita 100% offline, regola 4)** â€” entrambe le immagini `E2E_RESULT=PASS` (FAILS=0), `LicenseStatus=1`, `orbit --verify` DevUser **80/0/0** (SYSTEM 71/6/3, HKCU per design), *session shell* Smooth (no Explorer, no barra WinRust), *catalog apps* 24/24 (con FluentInfo), *dev tools* (Claude Code 2.1.358, RTK, gh, Vulkan, Pandoc, WSL idle), *upscayl* Vulkan, updater (indice 9), WinRust 7/7, icone desktop.
- **ISO completa** `_v44.iso` `aa9178c2â€¦` (17.571.004.416 B), USB `_v44_usb8g.img` `faad8c91â€¦`: convergenza 3561 s, RAM a riposo 961 MB, 61 proc/60 svc, manutenzione ok 385,8 s (âˆ’2271,7 MB, drift 0), self-heal ok 22,3 s 15/15, LZX 30/30 +2281 MB, upscayl 17,1 s.
- **netinstall** `_v44_net.iso` `10face58â€¦` (831.037.440 B) + mirror LAN `/v44` Ed25519 (`0b2660eeâ€¦`, 426 file, 7.721.833.167 B): convergenza 3064 s, RAM 970 MB, 60 proc/59 svc, manutenzione ok 322,4 s (âˆ’1934,6 MB, drift 0), self-heal ok 21,9 s 15/15, pulizia CWNET=False, upscayl 19,2 s. Nota: un primo tentativo era fallito solo su *reboot-persist* (canale virtio-serial di QGA bloccato lato host dopo il riavvio in-guest, con la VM avviata e la shell Smooth attiva; QGA ripristinato in 20 s con `qm stop/start`); ri-eseguito â†’ PASS.

---
## Pubblicazione pubblica su GitHub (2026-12-27, post-v43)

Lavoro di repository dopo il tag `v43`. **Gli ISO v43 non vengono ricostruiti: gli hash restano quelli.**

- **Repository pubblico** `daubog44/windows-linuxporn`: README in stile *Linuxporn* con screenshot
  (`docs/screenshots/v43-*.png`), badge CI/Release, `LICENSE` **MIT** per codice e documentazione del progetto
  (componenti di terze parti e `iso/assets/oem/` restano dei rispettivi titolari).
- **CI/CD** (`.github/workflows/`): `ci.yml` (push/PR) fa `bash -n` di tutti gli script, parsing dei `.ps1` con
  `pwsh`, validazione JSON, controllo di `releases/manifest.json`, *secret scan* e `cargo test` dei crate
  (`cachywin-shell`, `cachywin-control`) su windows-latest; `release.yml` (tag `v*` / dispatch) estrae le note dal
  changelog, genera `SHA256SUMS` e crea/aggiorna la Release con manifest e screenshot.
- **Pubblicazione release**: `scripts/github-release.sh` divide le immagini ISO/USB in parti `.part-aaâ€¦` < 1900 MiB
  (estratte con `dd`, senza raddoppiare lo spazio), scrive `SHA256SUMS.txt` (file interi + parti) e carica con
  `GH_TOKEN` in modo idempotente; `scripts/download-release.sh` scarica, riassembla e verifica lo SHA256.
- **Slug del repository**: i default passano a `daubog44/windows-linuxporn` in `control/cachywin-control/src/update.rs`
  (`RELEASES`), `scripts/update-publish.sh`, `scripts/netinstall-publish-gh.sh`, `scripts/netinstall-pull-gh.sh` e nei
  docs (`UPDATES.md`, `NETINSTALL.md`). **Orbit 0.44.1** ricompilato (`orbit.exe`/`cachywin-control.exe`, sha256
  `3d8d27a43745cf3cce08c1293353fab93b9a5ad77c2ffc8f4fac54ca0078eef9`). Le ISO fino alla v43 gia' spedite puntano
  l'updater a `daubog44/CachyWin`: resta attivo il repo di **compatibilita'** `daubog44/CachyWin`, dove la release
  `updates-stable` viene ripubblicata, cosi' quelle installazioni continuano ad aggiornarsi.

---
## v43 (2026-12-27) - Claude Code, dotfiles, UniGetUI come negozio, Vulkan

Tre varianti costruite e provate con installazione pulita 100% offline su VM 9002 (regole 4 e 9): **ISO normale universale, golden
VM-optimized e netinstall**, tutte con l'helper di licenza offline del proprietario (**LicenseStatus=1**) e `orbit --verify` DevUser
**FAIL=0**. Orbit **0.44.0**, cachywin-shell **0.4.2**. Le misure E2E reali per variante (convergenza, RAM a riposo, manutenzione,
self-heal, conteggi verify) sono in `releases/manifest.json` e nella riga Â«Esiti E2EÂ» in fondo a questa sezione.

**Claude Code** (`docs/CLAUDE_CODE.md`)
- Claude Code 2.1.358, RTK 1.4.0 e GitHub CLI installati senza rete e nel PATH. **Nessun accesso incluso.**
- Voce nel menu Start e in WezTerm, impostazioni di partenza, quattro plugin ufficiali. RTK accorcia da solo l'output dei comandi
  (`git log -20`: da 10643 a 5029 byte).

**Aspetto e dotfiles** (`dotfiles/README.md`)
- Temi Catppuccin Mocha e Macchiato, RosÃ© Pine, Aurora, Brace: ora 10. Nove sfondi 4K nuovi: ora 14. Colori ricavati dal proprio sfondo.
- `CachyWin-Dotfiles.ps1`: applica, salva, esporta e ripristina le configurazioni, con copia di quelle precedenti.
- Corretto: qualche cambio di tema di fila faceva tornare la sessione a Explorer.

**App** (`docs/APPS.md`)
- Il negozio Ã¨ **UniGetUI**: tolta la pagina App Store di Orbit, il Microsoft Store resta assente.
- I motori di Filee (Pandoc, Ghostscript, FFmpeg) valgono per tutti gli utenti, non solo per chi ha installato.
- Obsidian apre un archivio di esempio; Syncthing resta spento finchÃ© non si accende (`docs/NOTES.md`).
- `-Restore` rimette le app mancanti; aggiornare o ripristinare non cancella piÃ¹ l'esito delle altre in `apps-last.json`.
- Valutati e non inclusi: FluentInfo (solo Store), Nilesoft Shell (non ha effetto in RustyFiles, DLL non firmata).

**Scheda video** (`docs/GPU_VULKAN.md`): Vulkan controllato e riparato da solo, calcolato dal processore se nessuna scheda lo offre. Upscayl
funziona anche nella VM (13 s per un'immagine piccola). Nessun driver si installa senza conferma.

**Consumi**
- WSL si ferma quando non lo usa nessuno: RAM da 2123 a 1146 MB. Pulsante *Spegni WSL* in Orbit.
- cachywin-shell a riposo: da 163 a 50 milioni di cicli al minuto.

**Verifica**: nove controlli nuovi in `orbit --verify`, due nell'E2E. Confronto fra tre shell in `docs/ROADMAP.md`; lista per il PC reale in
`docs/PHYSICAL_PC_TEST.md`.

**Esiti E2E** (VM 9002, installazione pulita 100% offline, tutte `E2E_RESULT=PASS` con FAILS=0, **LicenseStatus=1**, `orbit --verify`
DevUser **79/0/0**, *session shell* Smooth senza Explorer, *catalog apps* 24/24, *v43 dev tools* Claude Code 2.1.358/RTK/gh offline,
*upscayl vulkan* via Mesa lavapipe ~14 s, WSL a riposo):
- **normale** (universale): convergenza 3557s, RAM a riposo 968 MB (60 processi/60 servizi), manutenzione +2451 MB in 408s, self-heal 15/15 in 22s, LZX 32/32 (+2462 MB).
- **golden** (VM-optimized, dal WIM esistente con cache SWM HIT, nessuna ri-cattura): convergenza 3117s, RAM 962 MB, `golden-state.json` scritto, finalizer auto-rimosso.
- **netinstall** (mirror LAN v43 firmato Ed25519, 426 file): convergenza 3048s, RAM 970 MB, pulizia CWNET ok.

Hash completi per variante in `releases/manifest.json`; tag `v43`. Updater pronto (indice 9 componenti, 404 atteso: nessuna release GitHub pubblicata, credenziali assenti).

## v42 (2026-12-27) - Smooth al posto della barra WinRust, Orbit, 19 pacchetti offline, temi

Tre varianti costruite e provate con installazione pulita 100% offline su VM 9002 (regole 4 e 9): **ISO normale, golden e netinstall con
E2E_RESULT=PASS (FAILS=0)**, LicenseStatus=1, `orbit --verify` DevUser **PASS=71 WARN=0 FAIL=0**. Orbit **0.43.0**, cachywin-shell **0.4.1**, Smooth **0.5.0**.

**Barra e scrivania** (`docs/SHELL.md`)
- **Smooth** Ã¨ la barra, con Start, Alt+Tab, impostazioni rapide, appunti e cattura dello schermo. `cachywin-shell` tiene la sessione senza
  Explorer: sfondo, icone, Win+E/D/I/P, Win+Ctrl+T, Win+Maiusc+T. Tre modi con `CachyWin-Smooth.ps1`: `hybrid`, `explore`, `rollback`.
- Win+P ha un menu proprio (il pannello di Windows non compare senza Explorer). Una finestra fissata in primo piano ci resta anche con GlazeWM.
- **Starship** solo in WezTerm: il primo prompt passa da 1105 a 1495 ms. Altrove con `CACHYWIN_STARSHIP=1`.

**Orbit** (ex CachyWin Control): dieci pagine, 19 ottimizzazioni con stato e annullamento, avvii automatici e servizi, App Store, backup, temi,
scorciatoie con ricerca, PC sveglio, cartella Dev su un altro disco o NAS, rapporto diagnostico. Riga di comando: tutte le opzioni precedenti
piÃ¹ `--tweaks`, `--tweak`, `--undo`, `--awake`, `--awake-stop`, `--dev-link`. `cachywin-control.exe` resta come copia identica.

**App** (`docs/APPS.md`)
- 19 pacchetti offline dal catalogo, ognuno con SHA-256: Smooth, Starship, RustyFiles 1.3.4, Screenbox, NanaZip, FluentWeather, PDFgear,
  LosslessCut, LocalSend, Upscayl, Filee con i motori, Text Grab con OCR italiano, Krokiet, FluentCleaner, RustDesk, UniGetUI, Obsidian,
  Syncthing, Windows App Runtime.
- Tolti Lite XL, Everything, 7-Zip, MPC-HC, Strumento di cattura. WinRust: otto componenti; il suo Blocco note apre i file di testo.
- App predefinite impostate come le vuole Windows: 130 associazioni.
- FluentInfo non incluso: esiste solo nel Microsoft Store.

**Sistema**
- Cinque servizi spenti in piÃ¹ (`docs/SERVICES.md`). Il tema decide la trasparenza. `Desktop\Dev` Ã¨ un collegamento a `%USERPROFILE%\Dev`.
- Corretto: un lettore CD o di schede vuoto non Ã¨ piÃ¹ scambiato per una lettera fantasma (sui PC reali dava FAIL e la lettera veniva tolta).
- `CachyWin-AppConfig.ps1` rinnova i modelli delle versioni precedenti che l'utente non ha mai modificato.
- Le app sostituite vengono tolte anche da un WIM golden catturato prima o da una v41 aggiornata (`CachyWin-AppStore.ps1 -Setup`).
- Updater: indice con Orbit e temi; passaggio dalla v41 provato (`docs/UPDATES.md`).

**Build**: `scripts/fetch-apps.sh` scarica e verifica le app nella cache dell'host; `build-v36.sh` calcola la FAT32 sui file veri (~8,6 GB,
**chiavetta da 16 GB**) e si ferma prima di iniziare se manca spazio; `verify-v36.sh`, `e2e-test.sh`, golden e netinstall aggiornati.

**Misure E2E su VM 9002** (4 GB, 100% offline, link_down): tutte e tre le varianti **E2E_RESULT=PASS, FAILS=0, LicenseStatus=1**. `orbit --verify`
DevUser **PASS=71 WARN=0 FAIL=0** (SYSTEM 63/5/3, i check HKCU falliscono come SYSTEM per scelta). RAM a 10 min dall'avvio: normale 975 MB, golden 957,
netinstall 958 (Explorer spento, 69-71 processi). Convergenza 2840 s (golden) / 3114 s (netinstall) / 3555 s (normale). Manutenzione ok deriva 0 (349-363 s
la prima volta perchÃ© comprime le app, ~2,0-2,1 GB recuperati); self-heal ok 15/15 (~21 s). LZX 32/32 cartelle (~2,06-2,08 GB in ~310-320 s). Barra
**Smooth + cachywin-shell senza Explorer** (SMOOTH=1 GUARD=1 EXPLORER=0 TOPBAR=0), catalogo app **19/19**, updater RC=0 (404 atteso, nessuna release
GitHub), icone sul desktop ok. Layer ISO9660 + FAT32 verificati sull'host per normale e golden; ISO + USB + mirror Ed25519 per netinstall (421 file).

Nota build: la ISO normale spedita (277bae9f) e' stata ricostruita dopo il suo E2E per includere il solo ramo finalizer **golden-guarded** (vedi sotto):
su install normale il ramo e' saltato ($Golden=False), quindi il comportamento e' invariato; il finalizer nuovo e' convalidato dall'E2E netinstall v42
(stesso codice, percorso non-golden) e dall'E2E golden v42.

**Fix golden (v42)**: sull'immagine golden il generalize (sysprep) ricrea il profilo DevUser e i reboot extra esaurivano l'autologon dell'unattend
(`LogonCount`), lasciando il check *session shell* in FAIL (DevUser non rientrava in sessione, Smooth non partiva). Il finalizer, **solo su golden**
(`golden-image.json`), ora riscrive la Shell=cachywin-shell nel profilo attivo di DevUser (live con `RegFlushKey` o offline via `reg load` di NTUSER.DAT)
e ri-arma un autologon one-shot: *session shell* **PASS** su golden, varianti normale/netinstall invariate.

**Non provato**: Upscayl (serve una GPU con Vulkan), Pandoc dentro Filee, PC reale, piÃ¹ monitor, NAS vero.

---
## v41 (2026-12-26) - Updater firmato, backup a due livelli, icone sul desktop, audit delle app

Rilasciata: ISO normale universale, golden VM-optimized e netinstall, con l'helper di licenza offline del proprietario
in tutte (`LicenseStatus=1`), ricostruite dal payload a questo commit ed **E2E complete su VM 9002 (FAILS=0,
`--verify` DevUser FAIL=0)**. CachyWin Control **0.42.0**, cachywin-shell **0.2.0** (verifier a **63 check** DevUser: +5
vs v40 per updater/Backrest/icone). Esiti reali (VM 9002, 4 GB, install 100% offline/`link_down` tranne netinstall):

- **ISO normale (`_v41.iso`)**: `E2E_RESULT=PASS` (FAILS=0). Convergenza **3058 s** (âˆ’501 s vs v40). `LicenseStatus=1`.
  `--verify` DevUser **PASS=63 WARN=0 FAIL=0** / SYSTEM 58/1/4 (HKCU by design). Manutenzione ok 88,9 s drift 0,
  self-heal ok 19,7 s 15/15. RAM 991 MB a 10 min, 67 processi, 64 servizi. WinRust 5/5 (shell `cachywin-shell.exe`,
  no Explorer), LZX 15/15 (+196 MB in 50 s). Updater: task settimanale presente, `--check-updates` RC=0, indice 7
  componenti, stato scritto (404 atteso: nessuna release GitHub pubblicata). Icone desktop complete, Backrest spento.
  `_v41.iso` `afc4aa07â€¦` (13.204.074.496 B), `_v41_usb8g.img` `45b3625aâ€¦` (6.748.635.136 B).
- **Golden (`_v41_golden.iso`, VM-optimized, regola 9)**: ricostruita dal WIM esistente (`70c4cffe`, cache SWM HIT,
  nessuna ri-cattura) + payload v41 da `_v41.iso` (updater/backup/icone reinstallati al primo boot). `E2E_RESULT=PASS`
  (FAILS=0). Convergenza **2270 s** (ReviOS gia' nel WIM). `LicenseStatus=1`, `golden-state.json` scritto (GS=True),
  finalizer auto-rimosso. `--verify` DevUser 63/0/0. Manutenzione ok 77,8 s drift 0, self-heal 19,4 s 15/15. RAM 893 MB,
  50 processi. `_v41_golden.iso` `b9d95960â€¦` (17.308.289.024 B), `_v41_golden_usb8g.img` `42298737â€¦` (9.222.225.920 B).
- **Netinstall (`_v41_net.iso`, da CD con rete + mirror LAN v41)**: `E2E_RESULT=PASS` (FAILS=0). `mirror.txt` punta a
  `/v41`; WinPE/netget scarica e verifica il mirror firmato (408 file, 5,56 GB), poi installa. Convergenza **2663 s**.
  `LicenseStatus=1` (helper ricopiato su CWNET), pulizia CWNET=False. `--verify` DevUser 63/0/0. Manutenzione ok 41,1 s
  drift 0, self-heal 19,6 s 15/15. RAM 950 MB, 62 processi. `_v41_net.iso` `a946eb60â€¦` (822.263.808 B),
  `_v41_net_usb.img` `bd9e76e3â€¦` (988.807.168 B), manifest mirror `92c934c5â€¦` (`/var/lib/vz/netinstall/v41`).

**Spazio su disco**: per far stare le tre varianti v41 sul pool sono stati rimossi i FILE ISO/USB di v39 golden e v39
netinstall (2 release indietro); le entry v39 restano nel manifest come record storico (ricostruibili all'occorrenza).

- **Correzione importante: TCP CUBIC al posto di BBR2** (`Tune-NetworkHardware.ps1`). Su 24H2 BBR2 con il loopback a MTU grande
  blocca gli scambi su `127.0.0.1`: messaggi da 200 KB fermi dopo 0,4 MB, contro 100 MB in 0,35 s con CUBIC (predefinito di Windows).
  Colpiva qualunque programma che parli con se stesso in locale; il servizio di Veeam non partiva mai, ora parte in 4 s.
  Presente dalle versioni precedenti alla v41: il self-heal corregge le installazioni esistenti dopo che ricevono i nuovi script.
- **Updater** (`src/update.rs`, `docs/UPDATES.md`): manifest firmato Ed25519 su GitHub Releases o cartella locale,
  `--check-updates`, `--apply-updates [--dry-run|--repair]`, `--rollback-updates`, `--set-updates`, `--install-update-task`, `--json`,
  `--channel`; pagina GUI, riga in Dashboard, 3 controlli in `--verify`. Backup, diario, rename atomici e ripristino in caso di errore.
  Task `CachyWin-UpdateCheck` settimanale, solo controllo. Mai la parte licenza/OEM. Pubblicazione: `scripts/update-publish.sh`
  (indice `scripts/update-components.json`, `components.json` generato e controllato dalla build).
- **Backup** (`docs/BACKUP.md`): `CachyWin-Backup.ps1` e `CachyWin-AppStore.ps1` con `appstore-catalog.json`. Veeam Agent Free per
  l'immagine; per i file restic 0.20.0 con Backrest 1.15.1 (al posto di Kopia, usato nella prima stesura); UrBackup e Hasleo come
  alternative; Veeam B&R Community Edition come scheda per chi gestisce piu' PC. Niente di tutto questo e' nella ISO.
  - **Backrest acceso solo a richiesta** (`src/backrest.rs`, `--backrest`, `--backrest-stop`): collegamenti "Backrest Backup" e "Backrest
    Stop", spegnimento dopo 15 minuti senza uso, mai durante backup, ripristino, prune o check. I backup giornalieri li fa `restic.exe` dal
    task `CachyWin-BackupFiles` con la configurazione di Backrest. Nuovo controllo in `--verify`: Backrest non deve restare acceso.
  - App Store: installazione da zip con versione, aggiornamento e rimozione.
- **Icone sul desktop con la shell WinRust** (`cachywin-shell` 0.2.0, `docs/WINRUST.md`): disegnate sullo sfondo, senza Explorer; menu col tasto
  destro. Il setup rimette i collegamenti che il primo accesso cancellava; nuove icone Lite XL e Backup (`--page backup`).
- **CachyWin Control si apre subito**: l'audit (~21 s sulla VM) gira in background. Prima la finestra restava vuota, e "non risponde", a ogni
  avvio e dopo ogni pulsante.
- **Collegamenti Web**: `CachyWin-WebLink.ps1` crea sul desktop un'icona per Proxmox, NAS, router o qualsiasi pagina.
- **App** (`docs/APP_CONFIG_AUDIT.md`): PowerShell si apre in ~490 ms invece di 1480-1970; WezTerm si apre anche senza GPU; i nuovi
  utenti ricevono la configurazione WezTerm completa; il finalizer non riscrive piu' `cachywin_lgpo.txt`.
- `--verify`: il controllo "Admin" legge i privilegi del processo; "TCP BBR2" diventa "TCP CUBIC".
- `iso/build-v36.sh`, `iso/verify-v36.sh`, `scripts/e2e-test.sh` aggiornati (`bash -n` ok; **non eseguiti** su una ISO v41).

**Provato su VM 9002** (v40 golden, 4 GB, file v41 copiati a mano): test Rust 16/16 e 8/8; `--verify` da DevUser **PASS=63 WARN=0 FAIL=0**;
updater da cartella e HTTP: controllo, prova a vuoto, applicazione 2,2 s, rollback 0,3 s con hash originali, manifest e archivio
manomessi rifiutati, 404 gestito, task ricreato dal self-heal;
restic e Backrest su secondo disco e su NAS SMB con password (ripristini identici), arresto rimandato durante backup e ripristino, 0 processi
a riposo; Veeam su NAS SMB 9,1 GB in 5 min 20 s; icone, menu, collegamenti Web, Start e Win+E con la shell WinRust;
`--repair`, e registrazione del task durante l'aggiornamento su un sistema che non l'ha.
**Ripristino bare-metal completo con Veeam**: immagine 9,1 GB in 6 min 9 s, Recovery ISO da 742 MB in 5 min 28 s, avvio dalla ISO con
Secure Boot, ripristino di EFI e C: in 4 min 37 s sullo stesso disco; Windows riparte, `LicenseStatus=1`, file del backup presenti e
file successivi assenti.

**Provato in questo giro (release v41)**: build delle tre ISO + E2E complete su VM 9002 (normale, golden, netinstall),
tutte `E2E_RESULT=PASS` (FAILS=0), `LicenseStatus=1`, `--verify` DevUser 63/0/0, maintenance/self-heal con JSON scritto,
updater (task + check offline), icone desktop, Backrest spento a riposo. Hash in `releases/manifest.json`.

**Non provato**: pubblicazione su GitHub Releases (mancano le credenziali `gh`/token sull'host: gli script netinstall e
updater sono pronti in modalita' PIANO, il controllo updates risponde 404 finche' non si pubblica), applicazione
automatica dell'update in produzione, rollback delle policy con un file davvero diverso, ripristino Veeam dalla rete, su
disco vuoto o hardware diverso, supporto su chiavetta, installazione di UrBackup e Hasleo, PC reale con GPU.

---

## v40 (2026-12-26) - Shell WinRust al posto di Explorer, LZX sulle app, mirror netinstall globale

Rilasciata: ISO normale universale, golden VM-optimized e netinstall, con l'helper di licenza offline del proprietario
in tutte (`LicenseStatus=1`), ricostruite dal payload a questo commit ed **E2E complete su VM 9002 (FAILS=0,
`--verify` FAIL=0)**. Verifier CachyWin Control **0.40.0**.

- **WinRust 0.8.9 come shell di sessione** (`CachyWin-WinRust.ps1`, dettagli in `docs/WINRUST.md`): `topbar`, `rust-search`, `rtaskmgr-win32`, `rust-settings`. `WinRust.exe` ufficiale, SHA256 `483504e5...dc19` uguale al manifest della release e al digest GitHub, ricontrollato prima di ogni uso. Esclusi rust-explorer, wintools, photoview, wiztree, rust-shortcuts, debloat, purge.
  - Il task `WinRust-update` (SYSTEM, ogni ora, da internet) viene disattivato: la versione resta quella provata.
  - `taskmgr.exe` apre `rtaskmgr-win32`; Argus resta installato.
- **`cachywin-shell.exe`** (Rust, nuovo): shell in `HKCU\...\Winlogon`, solo per l'utente. Avvia e sorveglia `topbar`; fa ciÃ² che faceva Explorer: chiavi `Run`/`RunOnce` ed Esecuzione automatica (rispettando le voci disattivate), sfondo, Win+E su RustyFiles, e, solo quando serve, `ShellAppRuntime` per Impostazioni di Windows e app Store (prima apertura ~10 s, con un avviso di errore del programma che le chiama; sempre attivo costerebbe ~80 MB: 930 MB a 10 min). Se la barra non parte o continua a chiudersi rimette Explorer come shell con la sua taskbar (23 s con `topbar.exe` mancante).
- **GlazeWM**: ignora i pannelli WinRust (Win+R perdeva il focus); Alt+Spazio passa alla ricerca, `wm-cycle-focus` va su Alt+X.
- **`CachyWin-DiskCompact.ps1`** (nuovo): LZX sulle cartelle statiche delle app, nel finalizer (massimo 240 s, bassa prioritÃ ) e nella manutenzione settimanale. WinSxS, `Windows\` e ProgramData non vengono toccati. `C:\Windows\Installer` provato e scartato (rapporto 1,0).
- **Golden**: prima della cattura `capture-golden.ps1` espande i file LZX e toglie WinRust (i suoi task porterebbero il
  SID dell'utente di deploy); su golden il payload v40 viene reinstallato al primo boot da `V36-AutoSetup`. La golden
  v40 e' ricostruita dal WIM esistente (il fix vive nei first-boot script dell'ISO), E2E golden come da regola 9.
- **Build (regola: ISO universale)**: il nuovo `WinRust-0.8.9.exe` (38 MB) faceva traboccare la FAT32 fissa da 6 GiB
  dell'immagine USB (`_v35_usb8g.img`, 493 MiB liberi vs 528 MiB di payload), che e' anche la sorgente della
  partizione FAT32 appesa alla ISO â†’ overflow su **entrambi** i layer. `iso/build-v36.sh` ora **ricostruisce la FAT32
  dimensionata sul contenuto + headroom** (come `golden/build-golden-iso.sh`), tenendo lo stesso layout di boot di
  `_v35` (GPT puro, part1 start 2048, tipo 0700 Microsoft basic data) â†’ **avvio UEFI invariato su PC reali e VM**.
  `_v40.iso` cresce a ~13,2 GB, `_v40_usb8g.img` a ~6,3 GB.
- **Mirror netinstall globale (roadmap punto 3, GitHub)**: `scripts/netinstall-publish-gh.sh` pubblica il payload su
  GitHub Releases (`daubog44/CachyWin`), dividendo i blob > 2 GiB (`install.swm` ~3,7 GB â†’ 2 parti < 1900 MiB) con
  **SHA256 per parte** in un `gh-manifest.json` **firmato Ed25519** (campi `globalBaseUrl`/`lanFallback` configurabili);
  carica anche il `manifest.json` schema-1 **identico al mirror LAN**. `scripts/netinstall-pull-gh.sh` ricostruisce
  ovunque un **mirror LAN identico e verificato** (parti + hash pieno contro la firma) che il **netget WinPE invariato**
  serve in `http://`: cosi' la disponibilita' e' globale senza cambiare il percorso di download gia' validato in E2E.
  Nessuna credenziale GitHub trovata nell'ambiente â†’ lo script e' pronto e in **modalita' PIANO** stampa i comandi
  `gh` esatti; **self-test locale OK** (408 file, solo `install.swm` diviso in 2 parti < 2 GiB, firme valide,
  reassembly corretto). Il percorso HTTPS diretto da WinPE resta documentato come lavoro futuro (`netget` e' senza
  TLS e il leg GitHub non e' E2E-validabile finche' non esiste una Release). Dettagli in `docs/NETINSTALL.md`.
- **E2E completa su installazione pulita (VM 9002, 4 GB, 100% offline â€” commit di release):**
  - **ISO normale (`_v40.iso`)**: `E2E_RESULT=PASS` (FAILS=0). Convergenza **3559 s** (+791 s vs v39 per la
    compressione LZX nel finalizer), **`LicenseStatus=1`**, `--verify` **DevUser PASS=58 WARN=0 FAIL=0** /
    SYSTEM 53/1/4 (HKCU by design). Manutenzione ok 96 s, **drift=0** (il riferimento drift e' ricatturato al primo
    boot â†’ i task WinRust **non** risultano come drift: il WARN visto sopra un'install v39 non si ripresenta),
    reclaimed 191,8 MB; self-heal ok 17,5 s 15/15. **RAM 964 MB a 10 min** (Explorer non in esecuzione), C: **10,01 GB
    (netti 8,76 GB)**. WinRust: componenti **5/5**, shell=`cachywin-shell.exe`, `topbar` attiva (bar=1, guard=1,
    **explorer=0**), auto-update off. **LZX 15/15 cartelle, +205 MB** liberati. Il "FAIL lettore CD" visto da 5.6 era
    un artefatto del test manuale: su install pulita **FAIL=0**.
  - **Golden (`_v40_golden.iso`, VM-optimized, regola 9)**: ricostruita dal WIM esistente (`70c4cffe`, cache SWM HIT,
    nessuna ri-cattura) + payload v40 da `_v40.iso` (WinRust ecc. reinstallati al primo boot). `E2E_RESULT=PASS`
    (FAILS=0): convergenza **2274 s** (+299 s vs v39 golden per WinRust+LZX, ma < 3559 s del normale perche' ReviOS e'
    gia' nel WIM), **`LicenseStatus=1`** (GS=True, finalizer auto-rimosso), `--verify` **DevUser PASS=58 WARN=0 FAIL=0**
    / SYSTEM 53/1/4, manutenzione ok 88 s reclaimed 321,9 MB **drift=0**, self-heal ok 18 s 15/15. Hash:
    `_v40_golden.iso` `5d95314fâ€¦` (17.307.805.696 B), `_v40_golden_usb8g.img` `e67a3ad3â€¦` (9.222.225.920 B).
  - **Netinstall (`_v40_net.iso`, da CD con rete + mirror LAN v40)**: `E2E_RESULT=PASS` (FAILS=0). WinPE/netget
    scarica i 408 blob dal mirror (`install.swm` + Installers con `WinRust-0.8.9.exe` + ReviOS + driver, 5,56 GB),
    installa da `CWNET`, converge a **2719 s**, **`LicenseStatus=1`** (helper offline del proprietario ricopiato su
    `CWNET`), `CWNET` rimossa (C: 39,9/40 GB), `--verify` **DevUser PASS=58 WARN=0 FAIL=0** / SYSTEM 53/1/4,
    manutenzione ok 40,4 s **drift=0**, self-heal ok 18,9 s 15/15, RAM 952 MB a 10 min, WinRust shell attiva. Hash:
    `_v40_net.iso` `7d9d2019â€¦` (821.780.480 B), `_v40_net_usb.img` `f30868acâ€¦` (987.758.592 B), manifest mirror
    `f35d6cc5â€¦` (408 file, 5.564.679.769 B).
- **Misura di 5.6 (riferimento, VM 9002 sopra un'install v39, desktop aperto, 10 min)**: RAM **928 â†’ 851 MB**, C:
  **11,79 â†’ 10,34 GB** â€” coerente con i numeri da install pulita qui sopra.
- **CachyWin Control 0.40.0**: ricompilato dai sorgenti di questo commit (verificato: compila pulito, stringhe v40,
  `--verify` funzionante; binario committato coerente coi sorgenti), 3 check nuovi (componenti WinRust, shell di
  sessione, compressione LZX) â†’ **58 check** totali come DevUser.
- **Limiti noti**: nessuna icona sul desktop (le disegnava Explorer); dopo la prima apertura delle Impostazioni di
  Windows gli ~80 MB restano occupati fino alla disconnessione. Win+I apre rust-settings e non li consuma.

## v39 (in sviluppo, 2026-12-21) - App preconfigurate, GlazeWM, Lite XL, niente WMP/Notepad

- **Netinstall (roadmap punto 3, variante opzionale; la ISO offline resta il default)**: `iso/build-netinstall.sh` ricava da `_v39.iso` una ISO da **821 MB** (contro 12,86 GB) e un'immagine USB da 988 MB. `install.swm`, Installers, ReviOS e driver extra (407 file, 5,53 GB) stanno su un mirror HTTP in LAN, con manifest firmato Ed25519 e SHA256 per file.
  - Nuovo downloader `cachywin-netget` (Rust, 655 KB, CRT statico: WinPE non ha curl nÃ© PowerShell): ripresa, 6 tentativi, fallback fra mirror. Il disco viene toccato solo dopo la verifica di rete e firma.
  - Setup parte da una partizione temporanea `CWNET` (8 GB) che `V36-PostBootFinalize` elimina al primo avvio, restituendo lo spazio a C:.
  - **Helper di licenza offline del proprietario incluso come nella ISO offline** (correzione del primo giro netinstall): `sources/oem/` (`oem.ps1` + `pkg/`, ~90 KB) resta sul supporto e il comando FirstLogon "OEM provisioning" Ã¨ nel `boot.wim`. Al deploy `run.cmd` ricopia `sources/oem` su `CWNET` insieme a Setup; il FirstLogon esegue `oem.ps1` dalla stessa unitÃ  di `install.swm` (la `CWNET`) e la licenza Ã¨ applicata in locale â†’ **`LicenseStatus=1`**, come per la ISO offline. `pkg/oem-provision.exe` resta byte-identico al repo (`cmp`, regola 10) e **non** entra in `boot.wim` (la WinPE resta snella). Il check "Provisioning OEM Windows IoT LTSC" di `--verify` passa e `LicenseStatus=1` Ã¨ criterio di esito dell'E2E netinstall come per le altre varianti (nessuna esclusione).
  - Niente copia FAT32 nella ISO; per l'avvio da CD Ã¨ ripristinato l'`efisys_noprompt.bin` Microsoft (quello di v35+ contiene lo shim+GRUB del Proxmox e da CD non parte).
  - `e2e-test.sh`: `E2E_VARIANT=netinstall`, `E2E_MEDIA=cdrom|usb`. CachyWin Control invariato (0.39.3): il sistema installato non ha funzioni nuove. Dettagli in `docs/NETINSTALL.md`.
  - Bug trovati durante i test e corretti: file da 0 byte non creati dal downloader; file copiati dal CD in sola lettura, che impedivano l'aggiornamento di `FirstLogon.ps1` e bloccavano AutoSetup; dopo un'interruzione brusca il launcher scambiava la partizione `CWNET` per il supporto.
  - **E2E netinstall finale su VM 9002 (da CD, con rete, build con l'helper di licenza, commit `5f6ff07`): PASS, FAILS=0.** `LicenseStatus=1` (LIC=1 a 1541 s, applicata dall'helper del proprietario ricopiato su `CWNET`), convergenza 2313 s, `--verify` **DevUser PASS=55 WARN=0 FAIL=0** / SYSTEM 51/0/4 (4 HKCU by design), manutenzione 29 s drift 0, self-heal 15/15, `CWNET` rimossa (C: 39,9/40 GB), C: 11,79 GB, RAM 1030 MB a 10 min. Hash: `_v39_net.iso` `e1883d7aâ€¦` (821.483.520 B), `_v39_net_usb.img` `7049309aâ€¦` (987.758.592 B), manifest mirror `325da57aâ€¦` (407 file, 5,53 GB). Dettagli in `releases/manifest.json`.

- **Fix finalizer bloccato (golden) e `DelegateExecute` errato (tutte le ISO)**: PowerShell 5.1 elimina gli argomenti vuoti, quindi `reg.exe add ... /d "" /f` scriveva `/f` come dato e perdeva il flag force. Se il valore esisteva gia' (hive Default catturata nel golden) `reg.exe` restava in attesa su "Value exists, overwrite(Yes/No)?" e `golden-state.json` non veniva mai scritto. Il blocco [2b] di `V36-PostBootFinalize.ps1` usa ora scritture .NET native; `verify-v36.sh` rifiuta il vecchio pattern. Provato su una copia della hive sulla VM 9002 (0,28 s, valori corretti); finalizer completo concluso in 260 s sulla VM golden, `golden-state.json` scritto e task auto-rimosso. **ISO normale e golden ricostruite col fix ed E2E complete PASS (vedi sotto).**
- **`CachyWin-MemoryProfile.ps1` circa 10 volte piu' veloce**: 13,8 s contro ~142 s sulla VM 9002, a parita' di risultato (41 task disattivati, 4 orfani). Faceva due `Get-ScheduledTask` per nome (~1,4 s l'una) per ognuno dei 45 task; ora enumera tutti i task una volta prima e una dopo. Vale per finalizer, self-heal e manutenzione. **Effetto misurato nell'E2E della ISO ricostruita: manutenzione 137,9 s -> 29,3 s, self-heal 128,9 s -> 16,9 s (a parita' di risultato).**
- **Editor di testo per tutti i giorni: Lite XL 2.1.8** (C + Lua, zip 2,2 MB, SHA256 `de4983f8...ec2` = digest GitHub). Sostituisce Notepad4: nessun Notepad, Notepad++ o Notepad4 nell'ISO, e niente piÃ¹ shim `C:\Windows\notepad.exe` / App Paths `notepad.exe`. Confronto su VM 9002, file di 2000 righe:
  - **Lite XL**: 9,4 MB privati, CPU ferma a 0,36 s dopo l'avvio;
  - **FerrisPad 0.9.11** (Rust/FLTK): 5,3 MB privati, ma consuma ~1 core da fermo (13,6 s di CPU in 14 s, anche con update/plugin spenti) e apre una porta TCP in ascolto (server MCP). Scartato.
  - Zed resta l'editor del codice (`.md/.json/.rs/.ps1`...); `.txt/.log/.ini/.cfg/.conf/.csv/.nfo/.reg/.inf/.bat/.cmd` â†’ Lite XL. Config `~/.config/lite-xl/init.lua` stile blocco note: niente albero file, toolbar, autocomplete o workspace; a capo automatico; tema One Dark come Zed; niente animazioni.
- **GlazeWM 3.10.1 di default** (tiling WM in Rust, MSI standalone 4,9 MB firmato, SHA256 `ad4122dd...583f`): installato offline, avviato a ogni logon dalla chiave HKLM `Run` (ReviOS la rimuove: viene ricreata).
  - Config `~/.glzr/glazewm/config.yaml`: niente Zebar (WebView2), gap 6 px, bordo solo sulla finestra attiva.
  - Fluttuano invece di andare in tiling: CachyWin Control, Argus, Everything, installer, dialoghi.
  - Tasti come i3: Alt+Invio WezTerm, Alt+E RustyFiles, Alt+B Helium, Alt+N Lite XL, Alt+1..9 desktop. Alt+Shift+P mette in pausa il tiling, Alt+Shift+E chiude GlazeWM.
- **App preconfigurate** (`CachyWin-AppConfig.ps1` + modelli in `Program Files\CachyWin\appconfig`). Al primo avvio i modelli vanno all'utente di setup e a `C:\Users\Default`; la manutenzione settimanale aggiunge solo i file mancanti, cosÃ¬ le modifiche dell'utente restano sempre.
  - **Helium**, policy `HKLM\SOFTWARE\Policies\Helium` (nomi verificati in `chrome.dll`):
    - obbligatorie: Memory Saver attivo alla massima efficienza (`HighEfficiencyModeEnabled=1`, `MemorySaverModeSavings=2`, come `aggressiveness=2` del profilo del proprietario) e `BackgroundModeEnabled=0`;
    - consigliate: DuckDuckGo + suggerimenti;
    - `initial_preferences` accanto a `chrome.exe`: zen mode, barra indirizzi minimale, tab verticali da 200 px, tema scuro in scala di grigi, first-party sets spenti, controllo ortografico en-US.
    - Le estensioni personali non vengono preinstallate.
  - **Zed**: config best-practice ricavata dal `default.json` upstream; tutte le chiavi sono state verificate e contiene solo ciÃ² che differisce dai default. Telemetria spenta, tema chiaro/scuro di sistema, autosave al cambio focus, format on save, soft wrap a bordo finestra, spazi visibili solo ai bordi, guida a 100 colonne, sticky scroll, inlay hint dei tipi, diagnostica inline, git blame inline (600 ms), parentesi colorate, icone/stato git nei tab, terminale PowerShell senza lampeggio con copia alla selezione, indentazione a 2 per JS/TS/JSON/YAML/HTML/CSS, Markdown senza format/trim. Niente keymap personale e niente `trust_all_worktrees`: resta il default sicuro.
  - **WezTerm** (prestazioni + UX):
    - niente controllo aggiornamenti nÃ© avvisi sui glifi, OpenGL, animazioni a 1 fps, cursore a barra fisso;
    - Ctrl+C copia se c'Ã¨ una selezione, altrimenti manda ^C; Ctrl+V incolla; clic destro incolla; Ctrl+clic apre i link;
    - split Ctrl+Shift+D/E, zoom pannello Ctrl+Shift+Z, navigazione Ctrl+Shift+frecce, launcher PowerShell/cmd/WSL Ctrl+Shift+L;
    - niente conferma alla chiusura nÃ© campanello, lo zoom del testo non ridimensiona la finestra (tiling);
    - nessuna scorciatoia Alt/Alt+Shift (sono di GlazeWM) nÃ© Ctrl+Alt (Ã¨ AltGr sulla tastiera italiana).
  - **GlazeWM, UX**: niente Alt+frecce (indietro/avanti nel browser) nÃ© Alt+D (barra indirizzi); il focus si sposta con Alt+H/J/K/L. Nuovi launcher: Alt+G Everything, Alt+C CachyWin Control, con nomi App Paths registrati da AppConfig.
  - **Zed, DX**: keymap VS Code, aiuto sulle firme mentre scrivi, estensioni HTML/TOML/Dockerfile/Lua installate al primo avvio online.
  - **Profilo PowerShell** (`Documents\WindowsPowerShell\profile.ps1`):
    - PSReadLine: ricerca nella cronologia con â†‘/â†“, completamento a menu con Tab, niente beep;
    - output UTF-8;
    - helper `ll`/`lt` (eza), `..`, `which`, `e <file>` (Lite XL), `zed .`;
    - prompt con il branch git letto da `.git\HEAD`, senza lanciare git.
    - Costo misurato: ~47 ms di codice, ~200 ms in tutto all'apertura di una shell (il resto Ã¨ il controllo di sicurezza di PowerShell sul primo script).
  - **Git (DX)**:
    - `fetch.prune`, `push.autoSetupRemote`, `pull.ff=only`;
    - `diff.algorithm=histogram` + `colorMoved`, `merge.conflictStyle=zdiff3`, `rerere`, `help.autocorrect=prompt`;
    - editor dei commit Zed (`zed --wait`).
    - Niente `fsmonitor`: lascerebbe un demone residente per ogni repo.
  - **Everything**: `%APPDATA%\Everything\Everything.ini` senza controllo aggiornamenti e senza client residente nel tray; l'indice resta nel servizio, la finestra si chiude del tutto.
  - **MPC-HC**: `HKCU\Software\MPC-HC\MPC-HC\Settings` con UpdaterAutoCheck=0, tema scuro, ripresa della posizione e proporzioni finestra. Al primo avvio vale per l'utente di setup e per l'hive Default; i valori giÃ  presenti restano.
- **Windows Media Player legacy rimosso**: `V30-AutoSetup` disattiva la feature `MediaPlayback`. MPC-HC resta il player; Media Foundation (`mfplat/mf/msmpeg2vdec`, usata da browser e giochi) Ã¨ un componente separato e resta.
- `CachyWin-FileAssoc.ps1` v39.0 aggiunge il fallback HKCR (`.txt` â†’ `CachyWin.Text` ecc.) per le estensioni senza alcun gestore. `assoc .txt` ora risponde anche prima che la policy venga applicata al logon.
- `CachyWin-Maintenance.ps1` ha il nuovo passo 7d: riapplica AppConfig (campo `appConfig` in `maintenance-last.json`).
- **CachyWin Control 0.39.2**, nuovi check:
  - "Windows Media Player legacy rimosso";
  - "Nessun Notepad/Notepad++";
  - "Helium Memory Saver massimo (policy)" (FAIL);
  - "GlazeWM tiling WM (autostart)".
  - 0.39.2: check di provisioning rinominato in `Sistema & Provisioning :: Provisioning OEM Windows IoT LTSC` (atteso `Status=1`); il wrapper `oem.ps1` esegue `oem-provision.exe` in un'unica passata.
  - Il testo predefinito ora viene riconosciuto come Lite XL. L'azione WSL di ripiego apre lo script con l'associazione e non piÃ¹ con `notepad`.
- **Build/verify/E2E**:
  - `build-v36.sh` copia AppConfig + `appconfig/`; `verify-v36.sh` ha i controlli v39 e fallisce se nel payload c'Ã¨ un file `notepad*`; `e2e-test.sh` ha le sonde v39. Bundle OEM (ora un unico `pkg/oem-provision.exe` autocontenuto, v4: 92160 B, SHA256 `b14082633a0194520b28dbf4c2e0f39ba09f464d45058e56647bf45e758d32b2`) e controllo `LIC=1` invariato; il verifier mostra solo `Status=1`.
  - `e2e-test.sh` rifatto (E2E harness v39.1): verifica sha256+size dell'ISO in uso contro `releases/manifest.json` (latest) prima di installare; **attende la fine di `CachyWin-SelfHeal-WU`** (task non piÃ¹ in `Running` e `selfheal-last.json` riscritto con `status=ok`, timeout ~480 s) **prima del reboot**, cosÃ¬ non viene piÃ¹ interrotto dopo 8 s; esegue `--verify` sia come **SYSTEM** via QGA (i 4 FAIL HKCU restano informativi) sia come **DevUser** via SSH (chiave del build host iniettata a runtime in `administrators_authorized_keys`, nessuna chiave nell'ISO â€” regola 8), dove `FAIL=0` Ã¨ criterio di release; chiude con un riepilogo PASS/FAIL leggibile ed exit code coerente. `run_v36_e2e.sh` ora delega a `e2e-test.sh`. Nota: `cachywin-control.exe` Ã¨ un'app GUI-subsystem, quindi via SSH non scrive su stdout; la sonda DevUser usa `--verify --out <file>` (scritto prima di toccare stdout) e rilegge il file con `powershell -EncodedCommand` (niente problemi di quoting col path `Program Files`).
- **Verifica su VM 9002** (payload v39 applicato all'installazione v38, dopo una corsa di manutenzione come SYSTEM): `--verify` **PASS=55 WARN=0 FAIL=0**, RAM 954-1009 MB senza sessione desktop. GlazeWM non Ã¨ stato ancora provato in una sessione desktop: la VM non ha autologon e SSH non apre il desktop.
- **E2E pulita v39 (VM 9002, offline, commit `5675471`)**: convergenza 2894 s; licenza offline applicata, `LicenseStatus=1`; `--verify` PASS=55 FAIL=0 come DevUser (51/0/4 come SYSTEM: i 4 FAIL sono check HKCU/profilo utente); manutenzione `status=ok` drift 0 (135 s), self-heal `status=ok` 15/15 (125,8 s).
- **ISO ricostruita con payload OEM v4 (commit `09f934c`)**: `oem-provision.exe` v4 (92160 B, SHA256 `b14082633a0194â€¦d32b2`), `install.swm` invariato (`9bdc43fc71cee344`), `verify-v36.sh` LAYER_OK su iso9660 e FAT32.
  - `_v39.iso` (= `_v36.iso`, hardlink): 12.859.475.968 B, SHA256 `26cd3a7a053ad2ed468ca9695d1041e819f79ca00b44baaa16feca5b9aec679c`.
  - `_v39_usb8g.img` (= `_v36_usb8g.img`, hardlink): 6.442.450.944 B, SHA256 `ff4b888d59b0b537ced97463d19eefb7da00d420252ece853ea71e5b23f1c65d`.
  - **E2E pulita offline su VM 9002 con la nuova ISO (harness v39.1, `E2E_RESULT=PASS`, FAILS=0)**: check ISO-vs-manifest PASS; convergenza **2850 s**; `LicenseStatus=1` (offline); manutenzione `status=ok` **137,9 s**, reclaimed **17,6 MB**, **drift 0**; self-heal atteso fino a fine corsa `status=ok` **128,9 s**, **15/15** policy; persistenza dopo reboot OK; `--verify` **DevUser PASS=55 WARN=0 FAIL=0** (SSH, RAM 1053/4028 MB, 66 processi, 64 servizi, C: 11,95 GB) e **SYSTEM PASS=51 WARN=0 FAIL=4** (QGA, i 4 FAIL sono check HKCU per design, RAM 1044 MB). `releases/manifest.json` aggiornato con hash e metriche reali.

- **ISO normale v39 ricostruita coi fix finalizer/memprofile (payload commit `04f3e68`, harness `50654a1`)** â€” regola 4 soddisfatta:
  - `_v39.iso` (= `_v36.iso`, hardlink): **12.859.500.544 B**, SHA256 `219574a61713caebb2f79bd2123284c8dc11c92b28490e64ea4d0bfd4bb1c354`. `install.swm` invariato. Build ISO **420 s**.
  - `_v39_usb8g.img` (= `_v36_usb8g.img`): 6.442.450.944 B, SHA256 `8bc0bbf469003170d0794de527b4eca1ffcc8f1c8dba6365303f0bbc04cbf88c`.
  - **E2E pulita offline VM 9002 (`E2E_RESULT=PASS`, FAILS=0)**: ISO-vs-manifest PASS; convergenza **2785 s**; `LicenseStatus=1` (offline); manutenzione `status=ok` **29,3 s** (era 137,9 s), drift 0; self-heal `status=ok` **16,9 s** (era 128,9 s), 15/15; persistenza dopo reboot OK; `--verify` **DevUser PASS=55 FAIL=0** e **SYSTEM 51/0/4** (4 FAIL HKCU per design). `DelegateExecute` ora stringa vuota (non piu' `/f`).

### Golden image pipeline (roadmap punto 2) â€” installazione in pochi minuti

- **Verifier `cachywin-control` 0.39.3**: nuovo flag **`--verify --ignore-user`**. I 4 check che dipendono dalla hive/profilo dell'utente (`TDR/Trasparenze`, `Mouse/Argus`, `Snipping PrintScreen`, `Cargo sccache`) sono marcati `user_scoped` (campo esposto anche nel `--json`) ed esclusi dal codice di uscita: come SYSTEM (QGA) o come Administrator built-in (Audit Mode) falliscono per design. Serve al gate golden per bloccare solo su FAIL reali. Binario ricompilato (MSVC + fxc), copiato in `iso/assets/tools/` e `control/cachywin-control/`: 3.841.024 B, SHA256 `0e7effb3e8552ab869f279902ab8fc3c69e435a3573003bae84a7bca1155509a`.
- **`golden/capture-wim.sh` riscritto**: cattura con wimlib **direttamente dal block device NTFS** (backend NTFS-3G integrato, preserva ACL/short-name/reparse point) invece che da una cartella montata `ntfs3`; **rilevamento dinamico** della partizione Windows (scansione `winload.efi` + `config`, label letta con `ntfslabel`, niente `p3` fisso); guardia VM 9001; `wimlib-imagex verify`/`info` dopo la cattura; parametro `compress` LZX|XPRESS|both con tempi/dimensioni misurati.
- **`golden/build-golden-iso.sh` corretto**: dopo lo split include **tutte** le parti `install*.swm` (prima solo la prima, immagine incompleta); ISO sorgente **parametrizzata** (`SRC_ISO`/3Â° arg, non piÃ¹ fissa `_v36.iso`); copia `sources/oem` dal repo; **stessa verifica di `iso/verify-v36.sh`** sui due layer (ISO9660 + FAT32) via override `OUT_ISO`/`OUT_USB`.
- **`golden/capture-golden.ps1` reso robusto**: gate **`--verify --ignore-user` ora BLOCCANTE** (niente sysprep se ci sono FAIL reali); **azzeramento** di `golden-state.json`, dei `*-last.json` e dei log prima del sysprep; **marcatore `golden-image.json`** (sopravvive a `/generalize`, sta in `ProgramData`); rimozione **Appx per-utente non provisioned** e **unregister distro WSL per-utente** che bloccano `/generalize`; poi `sysprep /generalize /oobe /shutdown`.
- **`golden/start-audit.sh` (nuovo, citato dal README)**: Audit Mode **deterministico** su VM 9002. Modo `reseal` (default): inietta nell'autounattend, pass `specialize`, un comando finale `sysprep /audit /reboot` e costruisce una ISO audit one-off (l'autounattend sopprime l'OOBE, quindi il solo `sendkey` Ã¨ una corsa); modo `sendkey` come fallback. Guardie su VM 9001; attende QGA + login Administrator.
- **`V36-AutoSetup.ps1`**: se trova `golden-image.json` salta lo step **[1/7]** (playbook ReviOS, giÃ  nel WIM); gli step [2]â€“[7] restano (riconfigurano l'utente fresco, riarmano i task). Percorso normale (marcatore assente) **invariato**.
- **`scripts/release.sh --golden`**: orchestratore build â†’ E2E â†’ Audit Mode â†’ convergenza (QGA) â†’ `capture-golden` â†’ `capture-wim` â†’ `build-golden-iso` â†’ E2E sulla ISO golden â†’ entry manifest **`variant: golden`** (sha256 WIM, commit, tempi reali). La release normale (senza `--golden`) resta il default e non cambia. `scripts/e2e-test.sh` accetta `E2E_ISO`/`E2E_EXPECT_SHA` per validare una ISO variante.
- **ISO ricostruita e ri-validata** con il verifier 0.39.3 e il guard golden in AutoSetup: `_v39.iso` (= `_v36.iso`) **12.859.482.112 B** SHA256 `0f4f30ed44c6248fc3619611f5d05947e7c3ba5cfdb8a54ca8c4ddf4bc8519ae`, `_v39_usb8g.img` SHA256 `8cfc8aa53bf3db91fb4359a358f8c78ea8ce80186764ac43a352d7f6278a1d68`. **E2E pulita offline VM 9002 `E2E_RESULT=PASS` (FAILS=0)**: convergenza **2817 s**, `LicenseStatus=1`, manutenzione `status=ok` 136,7 s reclaimed 18,7 MB drift 0, self-heal `status=ok` 127,2 s 15/15, `--verify` **DevUser PASS=55 FAIL=0** / SYSTEM 51/0/4. Conferma: il percorso d'install normale non regredisce.
- **Deploy golden "Why did my PC restart?" â€” indagine (1Âª ipotesi: servicing CBS pendente, POI SMENTITA)**. L'E2E sulla ISO golden (`_v39_golden.iso`) resta bloccata a `LIC=5 GS=False`: nessun logon DevUser, niente AutoSetup/PostBootFinalize/OEM. Diagnosi sulla VM 9002 (screendump + setupact/CBS via QGA): l'immagine deployata e' `IMAGE_STATE_UNDEPLOYABLE`, con `RebootPending`/`SessionsPending`/`PendingFileRenameOperations`. Prima ipotesi: il WIM generalizzato portava un servicing CBS pendente (debloat FoD `WorkFolders`/`EnterpriseClientSync` completato `hr=0x0` ma con sessione non assestata, `reboot count: 1`). **Migliorie applicate agli script** (restano, utili come robustezza/diagnostica): (1) `scripts/release.sh` â€” fase **"settle" reboot-until-clean** (max 3 cicli) tra E2E gate e cattura; (2) `golden/capture-golden.ps1` â€” gate pre-sysprep con **detection del pending corretta** (blocca su `RebootPending`/`RebootInProgress`/`PackagesPending`, sul **valore** `SessionsPending\Pending` o su sessioni **incomplete** `Complete<>1`, WU, `PendingFileRenameOperations` non vuote â€” **non** sulla mera esistenza della chiave `SessionsPending`, benigna: storico `Complete=1`, nessun valore `Pending`, che un reboot non svuota); (3) nuovo `scripts/release.sh --golden-only` (rifa' solo la golden di una versione gia' rilasciata, niente re-build/re-tag).
- **AGGIORNAMENTO â€” il pending-reboot NON era la causa: deploy golden ancora BLOCCATO (roadmap punto 2 APERTO).** Con detection corretta + settle, la cattura e' partita da una VM `IMAGE_STATE_COMPLETE` **pulita** (nessun pending reale), ma l'E2E golden e' tornata a bloccarsi **identica** (`LIC=5 GS=False`, OOBE "Why did my PC restart?", `IMAGE_STATE_UNDEPLOYABLE`). Prova che era un depistaggio: avendo catturato da VM con `RebootPending=False`, e' il **deploy stesso** a reimpostare `RebootPending`. Diagnosi definitiva: lo **specialize del deploy riesce** (`IMAGE_STATE_UNDEPLOYABLE â†’ SPECIALIZE_RESEAL_TO_OOBE`, `InstallWindows exit 0x0`; script CachyWin Specialize/DefaultUser/DriversExtra OK; `GeneralizationState=7`), ma la fase **OOBE/`windeploy.exe`** (`OOBEInProgress=1`) non raggiunge mai `IMAGE_STATE_COMPLETE` e **offline** mostra la pagina di recovery che richiede rete/WU â†’ nessun autologon â†’ DevUser non fa logon. **Nessun errore fatale** nei log (`setuperr`: solo "System disks found"; `SysprepCorrupt` vuoto; SystemApp OOBE CloudExperienceHost/ShellExperienceHost/AccountsControl/AAD **presenti**). Conclusione: e' la nota **incompatibilita' di `sysprep /generalize` + OOBE con immagini fortemente debloatate (ReviOS/MicroWin)** â€” la pagina windeploy "needs an update" e' incompatibile con l'install **100% offline**. Non e' un difetto degli script golden. Opzioni di sblocco in `docs/ROADMAP.md`. La ISO golden **non** e' stata aggiunta al manifest (fallisce la regola 9). La ISO/USB normale v39 resta valida e non regredisce.

- **CAUSA RADICE PROVATA del blocco golden OOBE (Dec 2026) â€” vedi `docs/GOLDEN_OOBE_DIAGNOSIS.md`.** Non e' l'incompatibilita' generica "ReviOS+OOBE" ipotizzata prima, ne' un componente mancante: `sysprep /generalize` de-seleziona le varianti kernel CPU-specifiche; la CPU host (i7-8565U) **non supporta LA57** (paginazione a 5 livelli), quindi al deploy `windeploy` marca per rimozione il kernel **LA57** (`reboot reason: STATICMARKING_BOOTCRITICAL`). La rimozione boot-critical va in `pending.xml`; al boot `poqexec â€¦ ValidateQueuedOps(864): c0000428` (**`STATUS_INVALID_IMAGE_HASH`**): l'hash del file kernel LA57 non combacia col manifesto CBS â†’ la transazione non si finalizza â†’ `windeploy` mostra "Why did my PC restart? / serve un update" (fatale offline). **Il loop e' auto-rigenerante al deploy** (test: azzerare `pending.xml`/`SetupExecute`/flag CBS + reboot â†’ `windeploy` lo ricrea identico), quindi il fix deve stare **pre-sysprep**; la fase "settle" non puo' aiutare (il reseal LA57 e' generato ex-novo dal generalize, non e' un pending preesistente). LA57 **non** e' una capability/feature rimovibile (solo 4 pacchetti CBS kernel); `sfc` mostra molte incoerenze "satellite package does not match" dal debloat FoD ReviOS â†’ **incompatibilita' strutturale component-store-debloatato â†” `generalize`+`windeploy`**. Opzioni di sblocco riviste in `docs/ROADMAP.md` (A: riparazione integrita' pre-sysprep con sorgente pulita = mantiene portabilita' full-HW; B raccomandata: golden "VM-optimized" `sysprep /generalize /mode:vm` = variante VM, ISO normale resta default universale). La scelta tocca la garanzia di portabilita' real-PC (regola 3) â†’ decisione del proprietario. Golden **non** nel manifest (regola 9 non soddisfatta); ISO/USB normale v39 invariata. VM 9002 lasciata stopped, VM 9001 mai toccata.

- **SBLOCCO golden â€” OPZIONE B scelta dal proprietario: golden "VM-optimized" (`sysprep /generalize /oobe /mode:vm`).** `golden/capture-golden.ps1` ha ora il parametro `-SysprepArgs` (default `/generalize /oobe /mode:vm /shutdown /quiet`, override anche via env `CACHYWIN_SYSPREP_ARGS`), iniettato nel task `GoldenFinalizeSysprep` (token `__SYSPREP_ARGS__`). `/mode:vm` resetta il SID ma **salta la ri-rilevazione hardware** al deploy: `windeploy` non riesegue la riconciliazione kernel CPU-specifica â†’ LA57 **non** viene marcato per rimozione boot-critical â†’ niente `pending.xml`/`poqexec c0000428` â†’ niente pagina "Why did my PC restart?". `scripts/release.sh --golden` logga la modalitÃ  VM-optimized e scrive nell'entry manifest `variant: golden` i campi `variantNote` (limite VM-only) + `sysprepMode` + `usbImg` golden. **Limite dichiarato (regola 3):** `/mode:vm` Ã¨ garantito solo su VM con lo stesso profilo HW virtuale â†’ la ISO golden Ã¨ una **variante opzionale per VM**, la ISO/USB **normale** (full `/generalize`) resta il **default universale/real-PC**. Un golden universale richiederebbe l'Opzione A (riparazione integritÃ  component store pre-sysprep con sorgente pulita), tenuta come percorso futuro. Docs: `docs/GOLDEN_OOBE_DIAGNOSIS.md` (sez. "Decisione e implementazione"), `docs/ROADMAP.md` (punto 2), `golden/README.md`.

- **E2E golden `/mode:vm` (VM 9002, commit `1afe707`) â€” causa primaria RISOLTA, punto 2 ANCORA APERTO per blocco secondario.** Pipeline completa: gate E2E ISO normale **CONVERGED 2856s** (`LicenseStatus=1`), settle CLEAN, cattura **WIM LZX 370s / 5.639.021.459 B (5,3 GiB)**, build ISO golden OK (2 layer verificati). **Al deploy golden:** (1) `/mode:vm` ha **eliminato il reseal kernel LA57**: sul deploy **niente `pending.xml`, `poqexec.log` vuoto, nessun `c0000428`**, CBS finalizza pulito, e il **primo OOBE raggiunge per la prima volta `IMAGE_STATE_COMPLETE` / `OOBEInProgress=0`** (causa radice provata ELIMINATA). (2) **Blocco secondario emerso:** `FirstLogon.ps1` (WinUtil/ReviOS) **rimuove `C:\Windows\Panther\unattend.xml` e riavvia DURANTE l'OOBE** (come `defaultuser0`, prima dell'autologon DevUser) â†’ al reboot `windeploy` rimarca **`IMAGE_STATE_UNDEPLOYABLE`** e **ricompare "Why did my PC restart?"** â€” stavolta **senza servicing pendente** (non e' piu' LA57, e' l'handoff OOBE/FirstLogon). Autologon non armato (`AutoAdminLogon` vuoto), RunOnce `oem.ps1` non parte â†’ `LIC=5`, `golden-state.json` assente â†’ E2E golden FAIL. **Golden NON nel manifest** (regola 9); ISO/USB normale v39 invariata. VM 9002 stopped, VM 9001 mai toccata. Evidenze/screenshot: `root@192.168.0.200:/root/golden_diag/golden_whyrestart_mode_vm.png`. **Next step** (prossimo giro, ~2,5h): rendere `FirstLogon.ps1` non-riavviante sotto OOBE/`defaultuser0` sul golden (guardia `golden-image.json`/`OOBEInProgress`), senza rimuovere `unattend.xml` a OOBE incompleto; non e' un retry di sysprep args. Dettagli: `docs/GOLDEN_OOBE_DIAGNOSIS.md` (sez. "Esito E2E golden con /mode:vm").

- **FIX blocco secondario golden â€” `FirstLogon.ps1` non-riavviante sotto OOBE sul golden (guardia `golden-image.json`).** **Scoperta sul percorso di deploy:** l'unattend reale NON Ã¨ generato da `autounattend.tpl`/`prep.ps1` (percorso legacy, mai invocato) ma da **`prep.cmd`** (lanciato da `run.cmd` nel `winpeshl` del `boot.wim`), che **concatena `tpl_1.part + tpl_2.part + tpl_3.part`** (â‰ˆ47 KB, = l'unattend osservato sulla VM) e lancia `setup.exe /unattend`. La sorgente **attiva** di `FirstLogon.ps1` Ã¨ quindi **`iso/assets/oem/tpl_3.part`** (non `autounattend.tpl`). Il fix Ã¨ applicato in **`tpl_3.part`** (e per coerenza anche in `autounattend.tpl`): in testa a `FirstLogon.ps1` ora `$CachyGolden = Test-Path 'C:\ProgramData\CachyWin\golden-image.json'`. Sul **golden** (`$CachyGolden=$true`): FirstLogon **non** rimuove `C:\Windows\Panther\unattend.xml`/`unattend-original.xml` (restano in `$removePaths` solo `Wifi.xml` e `Windows.old`) e **non** esegue `Restart-Computer` (fa `return` prima dell'attesa `UserOnce`); `V30-AutoSetup` gira comunque e **arma i task ONSTART/SYSTEM** `OemActivatePostReboot` (licenza) e `V36-PostBootFinalize` (golden-state). CosÃ¬ l'OOBE **completa**, **riavvia verso l'autologon DevUser**, e in quel boot i task ONSTART danno `LIC=1` e `GS=True`. Il marcatore `golden-image.json` Ã¨ in `ProgramData` (sopravvive a `/generalize`), scritto da `golden/capture-golden.ps1`. Sull'**installazione universale NORMALE** il marcatore Ã¨ **assente** â†’ `$CachyGolden=$false` â†’ FirstLogon rimuove `unattend.xml` e riavvia **come prima** (byte-identico, zero regressioni; unattend assemblato dai `.part` verificato XML well-formed + `FirstLogon.ps1` estratta parse-OK). Il fix Ã¨ **solo nel first-boot script dell'ISO** (non nel WIM): la ISO golden si ricostruisce dal WIM esistente (`70c4cffâ€¦`, OS invariato). **Causa radice DECISIVA (provata) del perchÃ© il fix non raggiungeva il deploy:** gli script che girano in WinPE (`run.cmd` â†’ `prep.cmd` â†’ assembla l'unattend dai `tpl_*.part` â†’ `setup.exe /unattend`) NON sono letti dai layer ISO9660/FAT32 ma da **`X:\sources\oem`, cioÃ¨ la copia BAKATA dentro `boot.wim` (image 2 "Windows Setup")**, che nessun build script aggiornava (il `tpl_3.part` in boot.wim era fermo al 15 Dic, `CachyGolden=0`). Per questo i primi rebuild non attecchivano (provato su VM: `prep.log` mostra `prep.cmd` che scrive unattend 47385 B pre-fix, `FirstLogon.ps1` deployata `CachyGolden=0`, nonostante ISO9660+FAT32 aggiornati). **Fix in `golden/build-golden-iso.sh`:** (1) `inject_oem_bootwim` aggiorna **`boot.wim` image 2 `/sources/oem`** con i soli file-script del repo (`tpl_*.part`, `run.cmd`, `prep.cmd`, `prep.ps1`, `autounattend.tpl`, `oem.ps1`â€¦ â€” **NON `pkg`**, rule 10) via `wimlib-imagex update --rebuild`; (2) lo stesso boot.wim aggiornato viene copiato anche nel layer **FAT32/part2** (quello che la VM/USB caricano come X:); (3) `sources/oem` del repo ri-applicato anche su ISO9660 e FAT32 (prima solo ISO9660). *Validazione E2E golden in corso (vedi bullet successivo).*

- **âœ… PUNTO 2 CHIUSO â€” ISO golden v39 ricostruita ed E2E completa PASS (regola 9 soddisfatta).** La ISO golden Ã¨ stata ricostruita **dal WIM esistente** (`/root/golden/install.wim`, `70c4cffe1d6a2e7câ€¦`, OS invariato, **nessuna ri-cattura**: il fix vive nei first-boot script dell'ISO, ereditati da `SRC=_v39.iso`) con `golden/build-golden-iso.sh`. Build golden **936 s** (split WIM 85 s â€” cache MISS; su cache HIT â‰ˆ0; `inject_oem_bootwim` + FAT32 + xorriso 17 GB + verifica 2 layer).
  - `_v39_golden.iso`: **17.224.826.880 B**, SHA256 `e05c6204a2a4714ff1864a9f27ca2ff3968f91cf3f862b1df4ae1e95d3422386`.
  - `_v39_golden_usb8g.img`: **9.178.185.728 B**, SHA256 `a673a06372e80609ca2fd6883cb3e4f0c97b4c3a80701f6c63b116ad5046c769`.
  - **E2E pulita offline VM 9002 su `_v39_golden.iso` (`E2E_RESULT=PASS`, FAILS=0)**: ISO-vs-manifest PASS; **convergenza 2098 s** (vs 2785 s ISO normale: ReviOS giÃ  nel WIM). Sequenza osservata: handoff OOBE superato â†’ QGA a 1163 s â†’ `PKG=True` â†’ **`LIC=1`** (licenza OEM offline) a 1276 s â†’ AutoSetup (skip [1/7] ReviOS) â†’ reboot â†’ **finalizer `FIN=True`** a 1859 s â†’ **`GS=True`** (golden-state.json scritto) a 2034 s â†’ finalizer auto-rimosso **`FIN=False`** a 2068 s â†’ **CONVERGED 2098 s**. Manutenzione `status=ok` **28,3 s** drift 0, self-heal `status=ok` **16,9 s** 15/15, persistenza dopo reboot OK, `--verify` **DevUser PASS=55 FAIL=0** / SYSTEM 51/0/4. **`LicenseStatus=1` + `--verify FAIL=0` = criteri di release soddisfatti.** Entry `variant: golden` aggiunta a `releases/manifest.json`. La ISO/USB **normale** resta il default universale; la golden Ã¨ variante opzionale **VM-optimized** (`/mode:vm`, solo stesso profilo HW virtuale).
- **Perf golden (roadmap punto 2 D)** â€” richiesta esplicita del proprietario, misure reali:
  - **`CachyWin-MemoryProfile.ps1` 2-enumerazioni** (giÃ  in `04f3e68`): nell'E2E dell'ISO ricostruita la **manutenzione passa da 137,9 s a ~28-29 s** e il **self-heal da 128,9 s a 16,9 s** (vale anche per il finalizer di primo boot â†’ convergenza piÃ¹ rapida).
  - **`golden/build-golden-iso.sh`**: lo **split del WIM Ã¨ cache-ato su sha256** (`SWM_CACHE`, `SWM_DIR`): quando cambiano solo gli script fuori dal WIM (layer ISO/oem) il WIM Ã¨ identico â†’ cache HIT salta lo split (misurato **85 s** â†’ ~0) grafÑ‚ando/copiando dalla cache; **hash ISO+USB in parallelo**. Nota onesta: `wimlib split` Ã¨ single-stream e `xorriso` genera l'ISO single-thread (I/O-bound sul WIM da scrivere), quindi **non parallelizzabili** â€” il guadagno reale Ã¨ non rifare lo split (e non ri-catturare il WIM) quando il WIM non cambia.
  - **`scripts/e2e-test.sh`**: poll di convergenza a **20 s invece di 30 s** (rileva i marker appena compaiono, stesso tetto di attesa), sleep post-rete 35â†’20 s, post-reboot 90â†’60 s e 60â†’45 s. Nessun criterio di release toccato.
  - **Distanza dai ~10 min:** la convergenza golden reale Ã¨ **2098 s (~35 min)**. Collo di bottiglia residuo: non Ã¨ l'apply del WIM (pochi min) ma la **sequenza seriale di primo boot** â€” `V36-AutoSetup` (CompactOS/XPRESS4K, MMAgent, NGEN/DISM) + **due reboot** (OemActivateâ†’LIC=1, poi finalizerâ†’GS=True), ciascuno con l'attesa OOBE/windeploy. I ~10 min richiederebbero di snellire/parallelizzare quegli step di primo boot o pre-applicarli nel WIM (lavoro futuro, non in questo giro).
- **Perf golden â€” primo boot piÃ¹ snello: convergenza 2098 s â†’ 1975 s (âˆ’123 s, E2E golden PASS)** (roadmap punto 2 D, richiesta del proprietario). Agisce sulla sequenza seriale post-QGA (gli unici step CachyWin ottimizzabili; `0â†’QGA` ~1201 s = apply WIM LZX 5,6 GB + OOBE e `LIC=1` ~1270 s restano, sono fuori dal primo-boot CachyWin):
  - **`V36-AutoSetup.ps1` â€” installer machine-wide saltati se giÃ  presenti nel WIM.** 7-Zip, Git, Node.js, Python, Everything, Argus, WezTerm, DigUp scrivono in `Program Files`/HKLM, che sopravvivono a `/generalize` e sono giÃ  nel WIM golden: se il binario finale esiste giÃ  si salta l'installer. I collegamenti e le chiavi **per-utente** (azzerati dal nuovo profilo) restano fuori dal guard e vengono sempre riscritti. **Idempotente**: su install normale pulito nulla Ã¨ preinstallato â†’ gli installer girano come prima (comportamento byte-identico, zero regressioni sul default universale).
  - **`V36-PostBootFinalize.ps1` â€” su golden saltato solo NGEN `executequeueditems`** (native image cache a livello macchina giÃ  nel WIM, nessun effetto su disco/drift). **DISM `StartComponentCleanup /ResetBase` resta eseguito anche su golden.**
  - **Nota onesta (scartata):** una variante che saltava anche `ResetBase` su golden dava **1908 s (âˆ’190 s)** ma lasciava il component store non ripulito â†’ la **prima manutenzione** passava da 28 s a **75 s** (con TrustedInstaller attivo durante il cleanup), il **drift audit** segnava **+1 svc** (nuovo WARN) e `C:` cresceva di ~0,45 GB. Guadagno (~48 s) non giustificato dalla regressione â†’ `ResetBase` mantenuto. Resta solo il taglio pulito degli installer + NGEN.
  - **E2E pulita offline VM 9002 su `_v39_golden.iso` (`E2E_RESULT=PASS`, FAILS=0)**: ISO-vs-expected PASS; **convergenza 1975 s** (QGA 1201 s, `LIC=1` 1270 s, `FIN=True` 1848 s, **`GS=True` 1944 s**, finalizer auto-rimosso); `LicenseStatus=1`; manutenzione `status=ok` **27,6 s** **drift 0**; self-heal `status=ok` **16,7 s** 15/15; persistenza OK; `--verify` **DevUser PASS=55 WARN=0 FAIL=0** / SYSTEM 51/0/4 (audit pulito, nessun WARN). C: 12,39 GB (netti 11,14).
  - Hash (payload commit `ab6276a`): `_v39.iso` **12.859.508.736 B** SHA256 `7edd046bf17325350ccdd9de247c6a8fc5c62e0c209325ea0968e6a9e72198f8`, `_v39_usb8g.img` SHA256 `7c52f9271db0dd309df7e7c9a3f8afc0f60e9b00d35000273c9f64bd9d28c0d5`; `_v39_golden.iso` **17.224.835.072 B** SHA256 `3b0fad8bfb5eaa2f2ff7638dccdb8e608f7584f1b2e8bef0197a2767dea2a06d`, `_v39_golden_usb8g.img` SHA256 `7b831ffebc0398108b52ab9ca5b8940f4de64eeac0c7d5cbd4d10b800a2cca47`.
  - **E2E ISO normale (regressione, `_v39.iso`): `E2E_RESULT=PASS` (FAILS=0)** â€” convergenza **2768 s** (invariata vs 2785 s baseline, nel rumore: su install pulito lo skip-installer Ã¨ no-op e il finalizer NGEN-skip Ã¨ golden-gated), `LicenseStatus=1`, manutenzione `status=ok` 27,3 s drift 0, self-heal `status=ok` 17 s 15/15, `--verify` **DevUser PASS=55 WARN=0 FAIL=0** / SYSTEM 51/0/4. Nessuna regressione sul default universale.
  - Verifier `cachywin-control.exe` **non modificato** (end-state identico: stesse app, store pulito, CompactOS attivo; nessuna nuova feature/policy/check) â†’ `iso/assets/tools/cachywin-control.exe` invariato (verify-v36.sh `cmp` OK).

## v38 (in sviluppo, 2026-12-21) - Optimizer in Rust, task in background, app predefinite leggere

- **CachyWin-Optimizer riscritto in Rust** (`control/cachywin-optimizer`, `windows-sys` 0.59, exe 220 KB, `opt-level=s` + LTO): stesso contratto della build C# (task SYSTEM all'avvio, `config.json` ricaricato a caldo, `optimizer.log`, mutex `Global\CachyWinOptimizerSingleton`, AC=Ultimate + timer 0,5 ms / batteria=Balanced, EcoQoS + SmartTrim sotto pressione con processo in primo piano escluso, purge della standby list). L'ISO include l'exe precompilato (`iso/assets/tools/CachyWin-Optimizer.exe` â†’ `Program Files\CachyWin`); `V30-AutoSetup` compila il `.cs` con `csc` solo se l'exe manca. **VM 9002: 15,4 â†’ 0,94 MB privati, 217 â†’ 74 handle**, timer 5000Ã—100 ns e piano Ultimate confermati, seconda istanza rifiutata dal mutex; pressione forzata (`freeThresholdMB=32768`): standby 340 â†’ 45 MB, processo stabile a 0,91 MB.
- **Task pianificati**: `CachyWin-MemoryProfile.ps1` (sezione 5, v38.0) disattiva 45 task di funzioni rimosse o inutilizzate: Family Safety, Sustainability, CloudRestore, AppListBackup, DeviceDirectoryClient, Device Information, OneSettings, RetailDemo, PushToInstall, InstallService, OOBE apps scan, UnifiedConsent, IntelligentPwdless, sync lingua/penna, PerformanceTrace, DiskFootprint Diagnostics, EDP/WIP, RemoteAssistance, EduPrintProv, Maps. Sono disattivati e non cancellati (`Enable-ScheduledTask` li ripristina) e SelfHeal/Maintenance li riapplicano dopo le CU. Restano attivi WU/USO, sincronizzazione ora, licenze (SPP), TPM, certificati, Defrag/TRIM, StorageSense, WinRE, WWAN/Wi-Fi, Location e pulizia stampa. **VM 9002 (come SYSTEM): 41 disattivati + 4 orfani InstallService (registrati, XML rimosso da ReviOS), task attivi 141 â†’ 103.** Come utente admin 20 task danno "Access denied": il profilo gira sempre come SYSTEM.
- **Associazioni file riparate**: LTSC/ReviOS hanno rimosso `notepad.exe` e Windows Media Player legacy, ma `.txt` puntava ancora a `txtfile` (comando assente) e `.mp4/.mkv/.mp3/.flac` a `WMP11.AssocFile.*`, mentre i `.png` restavano su Paint per via di `UserChoice`. Nuovo `CachyWin-FileAssoc.ps1`:
  - registra in HKLM i ProgId `CachyWin.Text` (Notepad4, se incluso, altrimenti Zed), `CachyWin.Code` (Zed), `CachyWin.Image` (Oculante) e `CachyWin.Media` (MPC-HC, se incluso);
  - ripara `txtfile` e i verbi Edit di `.bat/.cmd/.reg/.inf`;
  - con Notepad4 crea `C:\Windows\notepad.exe` + App Paths `notepad.exe`, cosÃ¬ `notepad` da script e installer funziona;
  - unisce le voci con quelle di Helium in `C:\ProgramData\CachyWin\DefaultAssoc.xml` (policy `DefaultAssociationsConfiguration`, valida per ogni utente);
  - viene chiamato da `V30-AutoSetup` (`-Install`), dallo stesso RunOnce dopo `Set-HeliumDefault.ps1` (che riscrive la policy) e da `CachyWin-Maintenance` (step 7c).
  - VM 9002: 52 associazioni, testo=Zed (Notepad4 non ancora incluso), immagini=Oculante.
- **MPC-HC 2.8.7 lettore audio/video predefinito** (`iso/assets/Installers/Apps/MPC-HC.2.8.7.x64.exe`, 22,9 MB, SHA256 `fd08fc63...de72ef` identico al digest della release GitHub clsid2/mpc-hc; le release ufficiali non sono firmate Authenticode). Non c'Ã¨ alternativa nativa: WMP legacy e l'app Lettore multimediale non esistono su questa base. Installato da `CachyWin-FileAssoc.ps1 -Install` e associato a 24 formati (video, audio, playlist). VM 9002: 8,7 MB privati durante la riproduzione (la VM non ha periferiche audio, quindi la riproduzione non avanza fino alla fine; non Ã¨ un difetto del player). `verify-v36.sh` controlla il payload. Editor di testo leggero: in attesa di scelta (Zed resta il fallback per `.txt`).
- **PowerShell**: valutato e non aggiunto. La 5.1 Ã¨ un componente dell'OS non rimovibile nÃ© aggiornabile; PowerShell 7 duplicherebbe il runtime (+113 MB ISO, ~250 MB su C:) e non esiste un'implementazione Rust di PowerShell. Dettagli in `docs/ROADMAP.md`.
- **CachyWin Control 0.38.0**: nuovi check `CachyWin-Optimizer build Rust (RAM privata) < 5 MB` (WARN), `Task in background inutili disattivati` (WARN, campione di 6 + totale task attivi), `Associazioni file (testo/immagini)` (FAIL: policy CachyWin + handler esistenti) e `Lettore multimediale predefinito` (WARN); titolo/CLI v38.
- **Build/verify ISO**: `build-v36.sh` copia `CachyWin-FileAssoc.ps1` e `CachyWin-Optimizer.exe` (sanity + syntax check); `verify-v36.sh` confronta l'exe byte per byte e controlla i richiami di FileAssoc in AutoSetup/Maintenance e la sezione task del profilo.
- **Verifica finale su VM 9002** (dopo reboot, uptime 14 min, WSL fermo): `--verify` **PASS=51 WARN=0 FAIL=0**, RAM 867-918 MB senza sessione desktop.
- **Nuovo `docs/ROADMAP.md`**: mappa dei sottosistemi con prioritÃ , decisioni (PowerShell, shell), app native â†’ alternative, golden image, proposta netinstall, backlog P0-P3.

## v37 (in sviluppo, 2026-12-20) - drift MMAgent/SysMain, servizi on-demand, metriche reali disco/RAM

- **Bug drift MMAgent (causa reale)**: i cmdlet MMAgent e lo store Memory Compression dipendono da `SysMain`; la v36 disabilitava `SysMain` su SSD/NVMe e chiamava `Disable-MMAgent` con piu' switch insieme, che si interrompe al primo switch non supportato -> `ApplicationPreLaunch=True` e, sui PC NVMe reali, **compressione spenta**. `CachyWin-SelfHeal.ps1` inoltre non riapplicava MMAgent.
- **Nuovo `CachyWin-MemoryProfile.ps1`** (fonte unica, `Program Files\CachyWin`, scrive `C:\ProgramData\CachyWin\memprofile-last.json`), chiamato da `V36-PostBootFinalize.ps1` (`-StopNow`), `CachyWin-SelfHeal.ps1` e `CachyWin-Maintenance.ps1` (step 7b):
  - `SysMain` **Automatic su ogni tipo di disco**; tipo disco dal disco che ospita `C:` (non il primo `Get-PhysicalDisk`, che sulla VM e' il bus SATA/USB): `EnablePrefetcher=0` su SSD/NVMe/virtuale, `2` su HDD (MediaType HDD o SpindleSpeed reale).
  - MMAgent un cmdlet per switch: Compression/PageCombining ON, PreLaunch/LaunchPrefetching/OperationAPI OFF; gli errori sono registrati solo se lo stato riletto non e' quello voluto.
  - Servizi on-demand: `vmms`, `WSLService`, `ssh-agent`, `ShellHWDetection` -> Manual (wsl.exe attiva WSLService via COM, WSL2/Docker usano `vmcompute`; `vmms` dal nuovo toggle GPUI). Disabled: `WalletService`, `PhoneSvc`, `SmsRouter`, `perceptionsimulation`, `WSAIFabricSvc`, `McpManagementService`, `workfolderssvc`, `RetailDemo`. Il self-heal ripristina solo lo Start type (nessuno stop di una sessione WSL/Hyper-V in uso).
  - `WlanSvc` Automatic quando esiste un adattatore Wi-Fi fisico (Manual non ha trigger: un portatile partiva senza Wi-Fi); invariato su PC cablati e VM.
- **`V36-AutoSetup.ps1`**: MMAgent per-switch con `SysMain` avviato prima; pagefile dinamico.
- **Pagefile dinamico**: `C:\pagefile.sys 1024 <RAM MB, clamp 4096-16384>` invece del fisso 4096/4096.
- **sshd**: su hardware fisico la regola firewall OpenSSH e' limitata ai profili Private/Domain (la password lab documentata non resta esposta su reti pubbliche); invariata su VM.
- **Pulizia residui (PostBootFinalize, prima di ResetBase)**: rimosso il provisioned `Microsoft.SecHealthUI`, disabilitate le feature `MicrosoftWindowsPowerShellV2Root`/`MicrosoftWindowsPowerShellV2` e `WorkFolders-Client`; rimosso `C:\ProgramData\CachyWin\WSL\rootfs.tar.gz` (28,6 MB) dopo l'import. **Correzione analisi**: il payload rimovibile in `ProgramData\CachyWin\WSL` e' ~104 MB, non 483 MB: `Ubuntu\ext4.vhdx` (379 MB) e' la distro importata e resta; `docker.tgz`/`hello-world.tar` restano per il setup offline di `Setup-WSL2-Docker.sh`. `Sense.Client` non e' rimovibile (pacchetto CBS permanente, `0x800f0825`).
- **CachyWin Control 0.37.0** (sorgenti): metrica **C: dati netti** (usato meno `pagefile.sys`/`swapfile.sys`/`hiberfil.sys`) + uptime nel KPI e nel riepilogo `--verify`; check MMAgent esteso (PreLaunch/LaunchPF), nuovo check `SysMain + store Memory Compression`, `vmms/vmcompute/HNS/WSLService` on-demand (FAIL solo se Disabled), `ssh-agent & ShellHWDetection` Manual (WARN), `WlanSvc` adattivo al Wi-Fi, `Pagefile dinamico` (WARN), `Residui OS rimossi` (WARN, "Richiede Admin" senza elevazione), `rootfs.tar.gz` tra i residui; nuovo toggle "Hyper-V VM Management (vmms) on-demand". Binario **ricompilato da sorgente** (Rust 1.100.1 + MSVC Build Tools 2022 / Windows SDK 26100, `cargo build --release`, 3,66 MB) e copiato in `iso/assets/tools/cachywin-control.exe`; `--verify` come DevUser su VM 9002: **PASS=47 WARN=0 FAIL=0** (RAM 952/4028 MB con WSL/Docker ancora attivo dal test, C: 11,90 GB, netti 10,65 GB).
- **Shell/compositor (valutati, non rimossi)**: `dwm.exe` non e' rimovibile su Windows 11 (lo avvia winlogon per ogni sessione, anche alla schermata di login: ~49 MB WS / 18 MB privati su VM 9002; se terminato viene riavviato). `explorer.exe` resta la shell: la modalita' shell di RustyFiles misurata in v36 usa piu' memoria privata (~60 MB + shellguard + ShellAppRuntime) di explorer (~28 MB privati), e senza explorer si perdono taskbar/tray/notifiche/Start/Win+X (StartMenuExperienceHost, ShellHost, sihost e ctfmon restano comunque). Shell alternative leggere (bbLean/LiteStep) sono non mantenute e binari di terze parti: non incluse.
- **Build/verify ISO**: `iso/build-v36.sh` copia e controlla la sintassi di `CachyWin-MemoryProfile.ps1`; `iso/verify-v36.sh` ne verifica presenza/richiami e fallisce se il finalizer disabilita ancora SysMain.
- **Test live su VM 9002 (installazione v36 esistente, non clean install)**: `ApplicationPreLaunch` True -> **False**, `SysMain=Running/Automatic`, store Memory Compression attivo; self-heal `status=ok` con MMAgent riapplicato; `wsl -d CachyWin-Ubuntu -e docker run --rm hello-world` -> `Hello from Docker!` con `vmms` fermo e `WSLService` Manual; dopo reboot: pagefile 1024 MB, **C: usato 14,92 -> 11,89 GB (dati netti 10,64 GB)**, PSv2/WorkFolders Disabled, SecHealthUI assente.

## v36 final fixes 10 (2026-12-20) - bundle OEM del proprietario e verifica end-to-end

- **Bundle OEM (`sources/oem/`)**: `oem.ps1` (wrapper del progetto: staging in `C:\Windows\Temp\pkg`, esecuzione del bundle, log, retry, cleanup) + `pkg/oem-provision.exe` (unico file autocontenuto; bundle OEM del proprietario, invariato); `iso/build-v36.sh` copia `sources/oem` e il wrapper in `sources/$OEM$/$1/Windows/Setup/Scripts/oem.ps1` (eseguito all'avvio da `OemActivatePostReboot`); `iso/verify-v36.sh` verifica wrapper e bundle in entrambi i layer; `.gitignore` include `!iso/assets/oem/pkg/*.exe`.
- **E2E finale (VM 9002, offline)**: convergenza 2624 s, attivazione automatica `LicenseStatus=1`, `C:\Windows\Temp\pkg`, `oem.log` e task `OemActivatePostReboot` rimossi; `--verify` DevUser `PASS=41 WARN=0 FAIL=0` (RAM 1054/4028 MB con SSH, 69 processi, 67 servizi, C: 14.85 GB); maintenance `status=ok (14.2 s, reclaimed=-3.4 MB, drift 0)`; self-heal `status=ok (15/15 policy, restored=0)`; WSL Docker `Hello from Docker!`; `Spooler/vmms/WSLService=Running/Automatic (Delayed)`; `cbdhsvc_*` intatto; RustyFiles default file manager attivo, `explorer.exe` shell, `rustyfiles` non in esecuzione; `EdgeCore` e `System32\Microsoft-Edge-WebView` assenti, runtime `EdgeWebView` presente.
- **Artefatti**: `_v36.iso` 12827711488 B `de12d7d494e21846b4d3145f30d32dbdabdf26a8071e79bf9a3c3fb9190affb3`; `_v36_usb8g.img` 6442450944 B `261ea04388a110598ed6979f37c2d4b44fdddf7b0c6776f231bd53fbdec3c101`.
- **Nota**: `cachywin-control.exe` non ricompilato dopo fixes 6: 41 check invariati (validati PASS=41).
## v36 final fixes 6 (2026-12-19) â€” servizi Auto (Delayed), pulizia disco Edge, RustyFiles file manager predefinito

- **Servizi**: `WSLService` e `vmms` portati su **Automatic (Delayed Start)** (come `Spooler`); `cbdhsvc_*` (clipboard) non toccato. `CachyWin-SelfHeal.ps1` ripristina `Start=2` + `DelayedAutostart=1` per `Spooler`/`vmms`/`WSLService`. WSL2/Docker e Hyper-V continuano a funzionare (avvio on-demand).
- **Disco**: rimossi `C:\Program Files (x86)\Microsoft\EdgeCore` (~714 MB, Edge rimosso) e la copia duplicata `C:\Windows\System32\Microsoft-Edge-WebView` (~533 MB); resta il runtime WebView2 registrato in `EdgeWebView` (serve a DigUp/Tauri). Risparmio ~1,25 GB.
- **RustyFiles** (`C:\Program Files\RustyFiles\current\rustyfiles.exe`, v1.2.2): registrato come **file manager predefinito** per l'utente (`HKCU\Software\Classes`: `Folder\shell\open|explore`, `Directory\shell\open`, CLSID Win+E `{52205fd8-...}`, This PC `{20D04FE0-...}`, Recycle Bin `{645FF040-...}`, con `DelegateExecute` vuoto come fa `default_fm::enable` di RustyFiles) + profilo Default. `explorer.exe` resta la shell di Windows (taskbar/Start invariati). La modalitÃ  shell di RustyFiles (guard in `HKCU\...\Winlogon\Shell` + Dock) Ã¨ stata provata su VM 9002: funziona ma non riduce la RAM (rustyfiles ~95 MB WS/60 priv + shellguard + ShellAppRuntime ~71 MB vs explorer 129 MB), quindi resta opt-in.

## Versione `v36` â€” chiusura audit e v36 final (2026-12-19)

Sezione finale che completa la v36 (sostituisce quanto superato nella sezione `v36` piÃƒÂ¹ sotto).
Lista completa delle modifiche rispetto alla ISO standard: `docs/CHANGES_VS_BASE_ISO.md`.

### Correzioni e implementazioni (11 punti audit v36)
- **NVIDIA**: GUID classe display corretto `{4d36e968-e325-11ce-bfc1-08002be10318}` (era `41ce`):
  HDCP off, preemption off, DisableDynamicPstate ora si applicano sulle GPU NVIDIA reali.
- **NVIDIA Profile Inspector** incluso in `C:\Program Files\CachyWin\bin\nvidiaProfileInspector.exe`
  (+ Reference.xml/config) e import silenzioso `-silentImport CachyWin-NVIDIA-Profile.nip` solo se GPU NVIDIA.
- **GPUI energia**: `actions.rs::set_power_mode` legge `ultimatePlanGuid`/`balancedPlanGuid` da `config.json`
  (fallback ai GUID classici); `OptimizerConfig` esteso con i due campi; `cachywin-control.exe` ricompilato da
  sorgente (MSVC Build Tools + Rust).
- **Windows Update**: `UsoSvc` (Update Orchestrator) su **Manual** in `V36-PostBootFinalize.ps1` (non piÃƒÂ¹
  Disabled) e `CachyWin-SelfHeal.ps1` non lo rimette piÃƒÂ¹ a 4; WU puÃ² scansionare con `NoAutoUpdate=0`.
- **Stampante**: `Spooler` su **Automatic (Delayed Start)** (Start=2, DelayedAutostart=1), flag accettato
  dal verificatore; `Toggle-Printer.ps1` e toggle GPUI restano.
- **WSL2/Docker offline**: payload in `Installers\WSL\` Ã¢â€ â€™ `C:\ProgramData\CachyWin\WSL\`: `wsl.msi` 3.0.5,
  Ubuntu base 24.04.5 rootfs, Docker Engine statico 29.10.2, immagine `hello-world`, `setup-in-distro.sh`;
  distro WSL2 `CachyWin-Ubuntu` importata offline con Docker configurato e hello-world caricata;
  `Setup-WSL2-Docker.sh` usa il bundle offline (fallback online solo se assente).
- **Profilo Default**: `.wslconfig`, `.wezterm.lua`, `.gitconfig`, `.cargo\config.toml`, menu WezTerm e
  `PrintScreenKeyForSnippingEnabled=1` scritti in `C:\Users\Default` (+ hive NTUSER.DAT).
- **Screenshot**: `PrintScreenKeyForSnippingEnabled=1` per DevUser e Default (Snipping Tool unico tool).
- **Cargo veloce**: `%USERPROFILE%\.cargo\config.toml` con `rustc-wrapper = "sccache"` (DevUser + Default).
- **DoH**: policy `DoHPolicy=1` (consentito non obbligatorio) in LGPO e self-heal.
- **Documentazione**: questa sezione, `docs/CHANGES_VS_BASE_ISO.md` (lista completa modifiche vs ISO base),
  MasterPlan aggiornato (NGEN + checkbox), README/changelog nella ISO aggiornati.
- **Verificatore**: 41 check (aggiunti `UsoSvc` Manual, PrintScreen, cargo config, profilo Default, DoH policy;
  check Spooler aggiornato ad accettare Auto/Delayed; `--verify` come DevUser).
- **Payload build**: `iso/build-v36.sh` copia `windows/bin/*` e `Installers/*` in entrambi i layer;
  `iso/verify-v36.sh` verifica NPI e i file WSL nei due layer; attivazione automatica garantita dal bundle
  OEM incluso nella build (`sources/oem/`).
- **Repo**: `.gitignore` aggiornato per `iso/assets/windows/bin/*.exe`; tag `v36` aggiornato.

---
## 1. Architettura della Pipeline 100% Automatica Offline

1. **ISO Ibrida Dual-Boot (BIOS + UEFI + GRUB Chainloader)**:
   - Costruita con `xorriso` (`-isohybrid-mbr`, `etfsboot.com`, `efisys_noprompt.bin`) e seconda partizione GPT FAT32 (`USBEFI`, sincronizzata byte-per-byte con `_usb8g.img`).
   - **GRUB UEFI** funge esclusivamente da chainloader per caricare i moduli NTFS su USB e avviare il bootloader Windows (`install.wim > 4 GB` / `install.swm` splittati a `3800 MB`). Nessun file GRUB viene installato sul disco fisso Windows.
2. **Automazione Setup (`unattend.xml` + `FirstLogonCommands`)**:
   - Generazione automatica `C:\Windows\Panther\unattend.xml` (`sources\oem\tpl_3.part`): partizionamento auto, utente `DevUser`, bypass OOBE/Account Microsoft/BitLocker, esecuzione automatica di:
     1. `Setup-OpenSSH.ps1` (OpenSSH Server automatico porta 22 + chiave + password `DevWin11!2026`).
     2. `sources\oem\oem.ps1` (staging del payload OEM e attivazione automatica dell'immagine).
     3. `FirstLogon.ps1` â†’ `V30-AutoSetup.ps1` / `V33-AutoSetup.ps1` (esegue tutta la configurazione offline CachyWin, installa ReviOS CLI + software e arma i task `SYSTEM ONSTART` post-reboot).
3. **Finalizzazione Post-Reboot (`NT AUTHORITY\SYSTEM`)**:
   - `OemActivatePostReboot`: completa il provisioning OEM dopo il commit CBS e si auto-elimina insieme a `C:\Windows\Temp\pkg`.
   - `V33-PostBootFinalize` (ex `V32-PostBootFinalize`): esegue le operazioni che richiedono privilegi `SYSTEM` (`sc.exe` su servizi protetti, `/Online /StartComponentCleanup /ResetBase`, `secedit SeLockMemoryPrivilege`, ri-asserzione `MMAgent` / `SvcHostSplitThresholdInKB`, AutoLogger ETW + ACL ReadOnly, IRQ affinity + hardware NIC tuning post-PnP, rimozione lettere fantasma RAW `0B`, cleanup residui) e si auto-elimina.

---

## 2. Storico delle Versioni (`v29` â†’ `v30` â†’ `v31` â†’ `v32` â†’ `v33`)

### Base `v29` â€” Fondamenta MicroWin/ReviOS + OpenSSH + Attivazione Ibrida
- Base OS: Windows 11 IoT Enterprise LTSC 2024 (`26100.1742`), privo di Store/UWP consumer.
- OpenSSH Server (`sshd` + `ssh-agent` Automatic, Firewall port 22 Open) preconfigurato per `DevUser`.
- Attivazione automatica in `oem.ps1` (payload OEM del proprietario; esito `LicenseStatus=1`).
- **Limiti superati nelle versioni successive**: finestra interattiva popup post-install, residui Microsoft Defender ripristinati da Windows Update, solo driver `NetKVM` presente, Microsoft Edge installato, nessuna pre-abilitazione Hyper-V/WSL 2.

### Versione `v30` â€” Full Offline AME/ReviOS CLI, Zero Popup, Virtualizzazione, Helium & VirtIO
- **Zero Popup & AME Wizard 100% Offline**:
  - Sostituito AME Wizard GUI con **`TrustedUninstaller.CLI.exe` v0.8.4** sul playbook `Revi-PB-26.10` (`<Requirements>` svuotati), pre-installando offline `vc_redist.x64.exe` (v14) e `RevisionTool-Setup.exe` (v2.15.2) con tutti e **6 i pacchetti CBS `2.4.0.0`** in `packages\winsxs\`:
    - `Revision-ReviOS-Defender-Removal`
    - `Revision-ReviOS-AI-Removal`
    - `Revision-ReviOS-OneDrive-Removal`
    - `Revision-ReviOS-SystemPackages-Removal`
    - `Revision-ReviOS-Telemetry-Removal`
    - `Revision-ReviOS-Xbox-Removal`
- **Rimozione Definitiva Microsoft Defender & Residui**:
  - `Windows-Defender-Default-Definitions` disabilitato offline via `DISM`; `C:\Program Files\Windows Defender` e `WdFilter.sys` rimossi; servizi `UCPD` e `wscsvc` disabilitati.
- **Rimozione Microsoft Edge & Helium Default Automatico**:
  - Edge rimosso (`msedge.exe` assente); `Helium` browser installato offline e impostato automaticamente come predefinito (`UserChoice` via Win32 `RegDeleteTree` + hash validi + GPO `DefaultAssociationsConfiguration`) per `http`, `https`, `.htm`, `.html`, `.shtml`, `.xht`, `.xhtml`, `.webp`, `.svg`, `.pdf`.
- **Hypervisor / Docker / WSL 2 Pre-abilitati Offline**:
  - Abilitati via `DISM` nel WIM: `Microsoft-Hyper-V-All`, `VirtualMachinePlatform`, `HypervisorPlatform`, `Microsoft-Windows-Subsystem-Linux`, `Containers`.
  - Patchato `vbs.yml` di ReviOS affinchÃ© `hypervisorlaunchtype` resti `Auto` (`HvHost` e `vmms` attivi).
- **Driver Completi Proxmox/KVM + LAN/Wi-Fi + DevTools Offline**:
  - Iniettati offline in `install.wim` e `boot.wim`: `balloon`, `fwcfg`, `netkvm`, `pvpanic`, `qxldod`, `smbus`, `viofs`, `viogpudo`, `vioinput`, `viorng`, `vioscsi`, `vioser`, `viosock`, `viostor`, `rt640x64` (Realtek LAN), `mtkwecx`/`mtkwl6ex` (MediaTek Wi-Fi 7), Qualcomm QCA61x4A/WCN685x/WCN785x, Atheros BT, piÃ¹ `qemu-ga-x86_64.msi` su QEMU/KVM.
  - DevTools offline: `7-Zip`, `Git 2.56.1`, `Node.js v26.15.0`, `Python 3.14.11`.

### Versione `v31` â€” Ispirazione CachyOS, Everything Search, VRAM RAM-Disk Dinamico, Cleanup Completo
- **Scheduler, Timer & Kernel (stile CachyOS)**:
  - `Win32PrioritySeparation = 0x26` (`38` dec: quanti brevi variabili, boost foreground elevato).
  - `GlobalTimerResolutionRequests = 1` + **`CachyWin-Optimizer.exe`** (`CachyWin-Optimizer.cs` compilato nativo con `.NET csc.exe`, **~2,5â€“4 MB RAM**, 0% CPU idle): forza risoluzione timer globale a **0,5 ms (`5000` Ã— 100ns)** via `NtSetTimerResolution` e pulisce la Standby List sotto soglia via `NtSetSystemInformation(MemoryPurgeStandbyList)` (`SeProfileSingleProcessPrivilege = True`).
  - `bcdedit`: `vsmlaunchtype off` (VBS/VSM off mantenendo `hypervisorlaunchtype auto`), `disabledynamictick yes`, `tscsyncpolicy enhanced`.
  - Mitigazioni/VBS: `EnableVirtualizationBasedSecurity = 0`, `HypervisorEnforcedCodeIntegrity\Enabled = 0`, `LsaCfgFlags = 0`, `FeatureSettingsOverride = 3`, `FeatureSettingsOverrideMask = 3`.
  - MMCSS (`SystemResponsiveness = 10`, `NetworkThrottlingIndex = 0xffffffff`, `Tasks\Games` High).
- **Memoria & Storage (zram/KSM + Pagefile + Everything)**:
  - `Enable-MMAgent -MemoryCompression` + `Enable-MMAgent -PageCombining` (`True` entrambi).
  - `pagefile.sys` fisso **`4096 4096` MB** su `C:` (`AutomaticManagedPagefile = False`).
  - **Voidtools Everything 1.4.1.1032 x64** (`Everything` service Running/Automatic) in sostituzione di `WSearch` (`Stopped/Disabled`).
- **Energia, MSI Mode & Rete**:
  - Piano **`Ultimate Performance`** attivo (`PROCTHROTTLEMIN = 5`, `CPMINCORES = 100`, USB selective suspend OFF, PCIe ASPM OFF, ibernazione OFF).
  - MSI Mode abilitato sui controller PCI supportati; Nagle OFF (`TcpAckFrequency = 1`, `TCPNoDelay = 1`, `TcpDelAckTicks = 0`).
- **GPU VRAM RAM-Disk Dinamico (`VramRamDisk-Manager.ps1` + ImDisk + GpuRamDrive)**:
  - Se VRAM < 8 GB (VM / iGPU): esce subito al boot (`0 MB RAM, 0% CPU`).
  - Se GPU >= 8 GB VRAM: alloca `R:` (`VRAM_CACHE`, 25% della VRAM, 2â€“8 GB, junction su `Desktop\Dev\.vram-cache`) quando l'uso VRAM Ã¨ < 25% per 15s e **smonta automaticamente `R:`** se l'uso VRAM > 45% o VRAM libera < 3 GB (zero TDR/stutter; nessun `pagefile.sys` su `R:`).
- **WSL 2 Dinamico & Cleanup Totale**:
  - Cartella **`Desktop\Dev`** (al posto di `C:\Dev`) con `.wslconfig` dinamico (`memory=50% RAM`, `swap=2GB`, `networkingMode=mirrored`, `autoMemoryReclaim=gradual`, `sparseVhd=true`, `pageReporting=true`) + `wsl.conf.template`.
  - Cleanup totale di `C:\ReviOS`, `C:\Installers`, `C:\Drivers_Extra`, `C:\Licenses`, `C:\prep.log`, `C:\Windows\Temp\pkg` e rimozione lettere fantasma RAW 0B (`D:`, `F:`) via `mountvol /d`.

### Versione `v32` â€” Chirurgia Low-Level (Offline Hives, CompactOS, IRQ Affinity, Thread Director, ETW Trim, WinSxS ResetBase)
Tutte le aggiunte integrate in **`_v32.iso`** sia negli **Hive Offline** (`SYSTEM`, `SOFTWARE`, `Default\NTUSER.DAT` dentro `install.wim` prima ancora del primo boot) sia negli script **`V32-AutoSetup.ps1` / `V32-PostBootFinalize.ps1`**:

1. **Chirurgia Avanzata WIM Offline (`install.wim`)**:
   - Join â†’ iniezione diretta registro negli hive offline â†’ ottimizzazione/ricompressione `LZX` multi-thread e split via `wimlib-imagex`.
   - Tentativo `DISM /Cleanup-Image /StartComponentCleanup /ResetBase` offline + esecuzione finale **`DISM /Online /Cleanup-Image /StartComponentCleanup /ResetBase`** post-ReviOS CBS per ridurre permanentemente `WinSxS`.
2. **Storage, CompactOS & NVMe Latency (`APST = 0 ms`)**:
   - **`compact /compactos:always`** (`XPRESS4K` su binari OS: risparmia ~2â€“3 GB su disco e riduce la file cache in RAM).
   - `stornvme\Parameters\Device`: `IdlePowerMode = 0`, `IoLatencyCap = 0`.
   - Sblocco Power GUID `0012ee47-9041-4b5d-9b77-535fba8b1442`: `Primary NVMe Idle Timeout` (`d639518a-...`) = **`0 ms`**, `NVMe NOPPME` (`fc7372b6-...`) = **`0`**.
   - NTFS offline + live: `disablelastaccess = 1`, `disable8dot3 = 1`, `memoryusage = 2`, `encryptpagingfile = 0`.
   - Verifica stato DirectStorage / BypassIO (`fsutil bypassio state c:\`).
3. **Interrupt Affinity & Kernel Scheduling su CPU Ibride**:
   - **`Enable-IrqTuning.ps1`**: oltre a `MSISupported = 1` + `DevicePriority = 3 (High)`, calcola dinamicamente P-Core fisici dedicati **fuori dal Core 0** (`DevicePolicy = 4`, `AssignmentSetOverride` bitmask `REG_BINARY` per GPU, Storage/NVMe e NIC; USB su `DevicePolicy = 5`).
   - **`Control\Session Manager\kernel`**: `ThreadDpcEnable = 1` (Threaded DPC su piÃ¹ core invece di saturare Core 0), `DistributeTimers = 1`, `IRQ8Priority = 1`.
   - **Thread Director / CPU Ibride (`54533251-...`)**: sbloccati (`Attributes = 2`) e impostati su AC: `HeteroPolicy = 0`, `HeteroThreadSchedulingPolicy = 2` (*Prefer performant processors*), `HeteroShortRunningThreadSchedulingPolicy = 2` (*Prefer performant processors*).
   - `Control\Power\PowerThrottling\PowerThrottlingOff = 1`.
4. **Taglio Rumore Kernel (ETW AutoLoggers) & Pipeline Grafica**:
   - Impostato **`Start = 0`** (sia negli hive offline che post-boot) su 15 AutoLogger non essenziali (`Circular Kernel Context Logger`, `DiagLog`, `FilterMgr-Logger`, `LwtNetLog`, `Microsoft-Windows-Rdp-Graphics-RdpIdd-Trace`, `NetCore`, `NtfsLog`, `ReadyBoot`, `ReFSLog`, `WdiContextLog`, `WiFiSession`, `CimFSUnionFS-Filter`, `DefenderApiLogger`, `DefenderAuditLogger`, `CloudExperienceHostOobe`). Restano attivi solo `EventLog-System`, `EventLog-Application`, `EventLog-Security`, `UBPM`, `RadioMgr`.
   - **`Control\GraphicsDrivers`**: `HwSchMode = 2` (HAGS ON), `TdrDelay = 10`; GameDVR/AppCapture disabilitati (`AllowGameDVR = 0`, `GameDVR_Enabled = 0`, `AppCaptureEnabled = 0`).
   - **`Toggle-MPO.ps1`**: utility rapida per testare MPO (`-Mode Disable|Enable|Status`).
   - **`Tune-NvidiaGpu.ps1`**: se rileva PCI `VEN_10DE` disabilita `NvTelemetryContainer`, applica `DisableDynamicPstate = 1` / `RMHdcpKeyglobZero = 1` e genera `CachyWin-NVIDIA-Profile.nip` (Force P2 State Off, Max Pre-rendered Frames = 1, Max Performance). Su VM senza NVIDIA esce con 0 overhead.

---

## 3. Riferimenti Build & Metriche Verificate

- **`_v30.iso`**: `12.282.894.336` byte â€” SHA256 `c9b6f1c3b1aa137ef5f446ef562298be7aed4563d149c8287d8c4cf2faedac61`
  - VM `9002` Idle: `1453,7 MB` RAM | `76` processi | `82` servizi | `MemoryCompression=False`
- **`_v31.iso`**: `12.288.139.264` byte â€” SHA256 `070637c938bb9e6c381765d8d797cf12483bb15a6171411a18f5aaf9ce033aa5`
  - **`_v31_usb8g.img`**: `6.442.450.944` byte â€” SHA256 `77654c1a3b248a2e2e8c2190647e6e166d8434eb37fa542702de6245d7ff5bb2`
  - VM `9002` Idle: `1313,6 MB` RAM | `73` processi | `71` servizi | `MemoryCompression=True` | `0` popup | `0` residui
- **`_v32.iso`**: `12.029.558.784` byte (`11,20 GiB`) â€” SHA256 `824038c5dc9df8b2d2dd9b57b0a554785cd7e992a91d540949006f80fa713830`
  - **`_v32_usb8g.img`**: `6.442.450.944` byte (`6,0 GiB`) â€” SHA256 `107e5a681338100097201f6239d68744d78f4d4679e40b6337c7d365f60bbdc2`
  - VM `9002` Verificata 100% offline (`link_down=1`):
    - Disco `C:\` occupato: **`12,46 GB / 39,88 GB`** (`CompactOS` attivo `XPRESS4K`, `DISM /Online /StartComponentCleanup /ResetBase rc=0`)
    - AutoLogger ETW attivi (`Start=1`): scesi a **`8`** (`EventLog-Application`, `EventLog-Security`, `EventLog-System`, `NetCore`, `RadioMgr`, `ReadyBoot`, `SpoolerLogger`, `UBPM`)
    - Kernel/Scheduler: `Win32PrioritySeparation=38`, `IRQ8Priority=1`, `GlobalTimer=1`, `ThreadDpcEnable=1`, `DistributeTimers=1`, `HwSchMode=2`, `TdrDelay=10`, `PowerThrottlingOff=1`, `stornvme IdlePowerMode=0`, `IoLatencyCap=0`, `NVMe Idle Timeout=0x0`, `HeteroThreadSchedulingPolicy=2`, `HeteroShortRunningThreadSchedulingPolicy=2`
    - IRQ Tuning (`V32-IrqTuning.log`): `Red Hat VirtIO Ethernet Adapter -> MSI=1 Policy=4(Specified) Core=1 Mask=0x2` (fuori dal Core 0)
    - Optimizer & Memory: `CachyWin-Optimizer.exe` attivo (`2,81 MB` WS, `TimerReq=5000 TimerCur=5000 PurgePriv=True`), `MemoryCompression=True`, `PageCombining=True`, `PagingFiles=C:\pagefile.sys 4096 4096`, `VramRamDisk` exit `0 MB` (`max=0MB`)
    - Stato Idle: `1453,1 MB` RAM (`72â€“73` servizi con Hyper-V/WSL/Containers/Everything/sshd/QEMU-GA attivi, CPU `8,1%` media post-boot, `C:\` privo di residui, lettere `D:`/`F:` rimosse via `mountvol /d`)
    - Attivazione & SSH: `end status=1`, `LicenseStatus=1`, `PkgTempExists=False`, accesso SSH password verificato su `DevUser@192.168.0.111` (`DESKTOP-BBMGV95\devuser`)

### Versione `v33` â€” VBS/VTL1 `0`, SearchHost `0`, `SvcHostSplitThresholdInKB`, Pulizia Capability, Tuning NIC, Energia AC/DC & Suite Rust Nativa
Tutte le aggiunte integrate in **`_v33.iso`** (negli Hive Offline + DISM WIM + `V33-AutoSetup.ps1` + `V33-PostBootFinalize.ps1`):

1. **Eliminazione `Secure System` (`VTL1` / `VBS_Status=0`), `SearchHost.exe` & `VramRamDisk` / `ImDisk`**:
   - Disattivato completamente `Secure System` (VTL1) via `HyperVVirtualizationBasedSecurityOptout = 1`, `KeyGuard\Enabled = 0` negli hive offline e `bcdedit /set loadoptions DISABLE-VBS,DISABLE-LSA-ISO` + `vsmlaunchtype off`. **`Hyper-V` / `WSL 2` / `Docker` restano al 100% funzionanti** (`HvHost`, `vmms`, `vmcompute`, `HNS` attivi).
   - Neutralizzato `SearchHost.exe` direttamente nell'immagine offline (rinomina sicura) mantenendo operativi `StartMenuExperienceHost` ed `Everything` (`SearchHost_Procs = 0`, risparmio ~100â€“177 MB RAM).
   - Rimossi completamente `VramRamDisk-Manager.ps1`, `ImDisk` e `GpuRamDrive` (zero driver RAM-disk o file residui).
2. **`SvcHostSplitThresholdInKB = 0x04000000` (64 GB) & Riduzione Processi/Servizi**:
   - Impostato `SvcHostSplitThresholdInKB = 67108864` (`0x04000000`) negli hive offline `SYSTEM` e post-boot: i `svchost.exe` scendono a **`24` processi** (`441,9 MB` totali), i processi complessivi a **`62`** a riposo e i servizi in esecuzione a **`62â€“66`**.
   - Confermati `Stopped / Disabled`: `WSearch`, `Spooler`, `DPS`, `CDPSvc`, `dmwappushservice`, `DoSvc`, `lmhosts` (`DiagTrack` rimosso). `smphost` e `nvagent` impostati su `Manual` (`BITS` resta `AUTO_START (DELAYED)` per Windows Update).
   - **Helper stampante 1-click (`C:\Program Files\CachyWin\Toggle-Printer.ps1`)**: permette di riattivare/disattivare istantaneamente il servizio `Spooler` quando serve collegare o usare una stampante (`-Mode Enable|Disable|Status`).
3. **Rimozione Offline Windows Capabilities Inutili via DISM (Preservando `WinSxS` + Driver Rete)**:
   - Rimosse **12 Capability offline (`rc=0`)** da `install_v33.wim`: `Browser.InternetExplorer`, `Hello.Face`, `Language.Handwriting`, `Language.OCR`, `Language.Speech`, `Language.TextToSpeech`, `Media.WindowsMediaPlayer`, `Microsoft.Wallpapers.Extended`, `PowerShell.ISE`, `OneCoreUAP.OneSync`, `Print.Management.Console`, `VBSCRIPT`.
   - *Nota tecnica trasparente*: `Microsoft.Windows.Sense.Client~~~~` restituisce `-2146498523` (`CBS_E_CANNOT_UNINSTALL` â€” pacchetto marcato permanente su LTSC), ma ha `0` processi e `0` servizi attivi; essendo stato rimosso `VBSCRIPT`, `cscript slmgr.vbs /xpr` segnala assenza del motore `.vbs` (la verifica licenza si legge via PowerShell `SoftwareLicensingProduct` o *Impostazioni â†’ Sistema â†’ Attivazione*).
   - **Preservati al 100%**: `WinSxS` + Windows Update (`/ResetBase rc=0`), `MSPaint`, `Notepad`, `SnippingTool`, `OpenSSH.Client`, `DirectX`, tutti i driver VirtIO/QEMU (`14` pacchetti) e **tutti i driver LAN/Wi-Fi** (`9` driver `Net` su `26` OEM totali).
4. **Blocco Permanente ETW AutoLogger + Large Pages CPU + DWM + Rete Hardware + Energia Dinamica AC/DC**:
   - **ETW AutoLogger**: `SpoolerLogger` definitivamente spento (`Start=0, Enabled=0, Status=0`) e protetto con **ACL `ReadOnly` per `SYSTEM`**; `ReadyBoot` impostato su `Start=1, Enabled=0` + ACL ReadOnly (`ACTIVE_AUTOLOGGERS_COUNT` ridotto a **`7`**; `NetCore` mantiene protezione kernel su `Set-Acl`).
   - **Large Pages CPU (`SeLockMemoryPrivilege`)**: abilitato via `secedit` (`rc=0`) per `DevUser` (pagine da 2 MB al posto di 4 KB per WSL/Docker/JVM/database/compilatori).
   - **Tuning Hardware Scheda di Rete (`Tune-NetworkHardware.ps1`)**: disabilita automaticamente Flow Control, EEE/Green Ethernet, Power Saving e Interrupt Moderation sulle NIC fisiche che li espongono e forza `*RSS = 1 (Enabled)` anche su NIC virtuali (`V33-NetHardware.log`).
   - **Effetti visivi DWM bilanciati**: `EnableTransparency = 0` e animazioni pesanti spente conservando ClearType e anteprime finestre.
   - **Energia Dinamica AC / Batteria (`CachyWin-Optimizer.exe`)**: monitora in tempo reale `SystemPowerStatus.ACLineStatus`: su **corrente AC** attiva `Ultimate Performance` + timer **`0,5 ms` (`5000`)**; su **batteria (DC)** passa automaticamente al profilo standard Windows `Bilanciato` rilasciando il timer forzato a 0,5 ms.
5. **Audit Hardware & Checklist UEFI/BIOS (`C:\Program Files\CachyWin\Check-Hardware-UEFI.ps1` + copia in `Desktop\Dev`)**:
   - I parametri firmware della scheda madre (Resizable BAR / Above 4G Decoding, profili XMP/EXPO/DOCP, VT-x/AMD-V + IOMMU, PCIe ASPM, disattivazione CSM/Fast Boot) **non possono essere scritti dal sistema operativo o da una ISO** per limiti architetturali hardware/UEFI. Lo script integrato esegue l'audit live di sistema (`SeLockMemoryPrivilege`, stato `BypassIO`, `VBS_Status`, virtualizzazione) e mostra la checklist esatta delle 5 impostazioni da attivare nel BIOS su PC reale.
6. **Suite Gratuita di App Rust + Dev CLI (100% Offline)**:
   - **Argus** (`C:\Program Files\Argus\argus.exe`, Rust + GPUI) â€” sostituto moderno e leggero del Task Manager.
   - **RustyFiles** (`C:\Program Files\RustyFiles\rustyfiles.exe`, Rust) â€” sostituto veloce di Esplora File.
   - **DigUp** (`C:\Program Files\DigUp\DigUp.exe`, Rust/Tauri) â€” ricerca semantica locale al posto dell'indicizzazione pesante (`SearchHost` disabilitato).
   - **WezTerm** (`C:\Program Files\WezTerm\wezterm-gui.exe` + `C:\Users\DevUser\.wezterm.lua`, Rust) â€” terminale GPU-accelerated al posto di Windows Terminal/conhost classico.
   - **Zed** (`%LOCALAPPDATA%\Programs\Zed\Zed.exe`, Rust + GPUI) â€” IDE ad alte prestazioni.
   - **Oculante** (`C:\Program Files\Oculante\oculante.exe`, Rust `egui`) â€” visualizzatore immagini istantaneo.
   - **Rust CLI Power Pack** (`rg.exe`, `fd.exe`, `bat.exe` in `C:\Program Files\CachyWin\bin` su `PATH`), piÃ¹ **Everything**, **Helium Browser** (predefinito `http`/`https`/`.pdf`, Edge assente), **7-Zip**, **Git**, **Node.js**, **Python**.

- **`_v33.iso`**: `12.180.869.120` byte (`11,34 GiB`) â€” SHA256 `112814f5b8e2d5552307e6f277a8f9d929e885d616873d9badf3e58735332119`
  - **`_v33_usb8g.img`**: `6.442.450.944` byte (`6,0 GiB`) â€” SHA256 `cfd94d9c1ce29577371c6ea4e17afe0b7fba91bb8a41c69350571c256410ffb3`
  - VM `9002` Verificata 100% offline (`link_down=1`):
    - Attivazione: `oem.log` `end status=1` (`LicenseStatus=1`), `PkgTempExists=False`, `OemRetryTaskExists=False`, `FinalizeTaskExists=False`
    - Idle verificato dopo NGEN (inclusa sessione SSH + Hyper-V/WSL/Everything/sshd/QEMU-GA/Optimizer attivi): **`1266,2 MB` RAM**, **`2,19%` CPU** (OS background < 0,5%), **`62` processi**, **`62` servizi in esecuzione** (`svchost` = `24` processi / `441,9 MB`)
    - Stato Kernel/Sicurezza/Storage: `SearchHost_Procs=0`, `SecureSystem_Procs=0`, `VBS_Status=0`, `HvHost`/`vmms`/`vmcompute`/`HNS` tutti `Running`, `CompactOS` attivo (`C:\` **`12,89 GB / 39,88 GB`** inclusa l'intera suite Rust + DevTools), `ACTIVE_AUTOLOGGERS_COUNT=7` (`SpoolerLogger` `Start=0/Enabled=0`), `SvcHostSplitThresholdInKB=0x04000000`, `SeLockMemoryPrivilege=Enabled`, `PowerMode=AC(Ultimate)`, `EnableTransparency=0`, `MemoryCompression=True`, `PageCombining=True`, `PagingFiles=C:\pagefile.sys 4096 4096`, `EDGE_EXE=False`, `Helium` default (`HeliumHTM...`), `Desktop\Dev` + `.wslconfig` presenti, zero residui e zero lettere fantasma (`D:`/`F:`).

### Tabella Comparativa Verificata (`v30` â†’ `v33`)

| Metrica verificata (VM `9002` idle) | `_v30.iso` | `_v31.iso` | `_v32.iso` | `_v33.iso` |
| --- | --- | --- | --- | --- |
| RAM usata (`Win32_OperatingSystem`) | `1453,7 MB` | `1313,6 MB` | `1453,1 MB` | **`1266,2 MB`** *(con SSH attivo)* |
| CPU media a riposo | n/d | ~1â€“2% | `8,1%` *(post-boot)* | **`2,19%`** *(Settled post-NGEN)* |
| Processi totali (`svchost`) | `76` | `73` | `77` | **`62`** (`24` `svchost`, `441,9 MB`) |
| Servizi `Running` | `82` | `71` | `72â€“73` | **`62â€“66`** *(Hyper-V/WSL/SSH attivi)* |
| `SearchHost.exe` / `Secure System` | Attivi | Attivi | Attivi | **`0` / `0` (`VBS_Status=0`)** |
| AutoLogger ETW (`Start=1`) | >20 | 15+ | `8` | **`7`** (`SpoolerLogger=0` + ACL) |
| Disco `C:\` occupato (post-setup) | n/d | n/d | `12,46 GB` | **`12,89 GB`** *(con 6 app Rust + CLI)* |
| `MemoryCompression` / `PageCombining` | `False` / `True` | `True` / `True` | `True` / `True` | **`True` / `True`** |
| Capability rimosse offline (DISM) | Base LTSC | Base LTSC | Base LTSC | **`12` rimosse** (`rc=0`, `WinSxS` intatto) |
| Energia dinamica AC/DC + Large Pages | Statico | Ultimate AC | Ultimate AC | **AC/DC Dinamico + `SeLockMemoryPrivilege`** |
| Suite App Rust (Argus, RustyFiles, DigUp, WezTerm, Zed, Oculante, CLI) | No | No | No | **Tutte preinstallate offline** |

### Versione `v34` â€” Centro di Controllo Rust + GPUI, Tuning Adattivo all'Hardware, Rust Dev Pack, LGPO
Dettaglio completo e valutazione voce per voce: `CachyWin_v34_MasterPlan.md`.
- **`cachywin-control.exe`** (Rust + GPUI 0.2.2, 3,5 MB): GUI con 4 schede (Dashboard & Verifica, Toggle Servizi & OS, Dev/WSL2/ReFS, Hardware & UEFI BIOS) + CLI `--verify [--json --out file]`. Toggle: Stampante, Bluetooth, SMB, Hypervisor Auto/Off, Energia AC/DC, SmartTrim/EcoQoS, Argus come Task Manager, MPO, Trasparenze, IPv6, Notifiche Push, Pulizia Residui.
- **WIM offline**: rimossa la capability Notepad (sostituito da Zed) e 16 font CJK (`244,8 MB`); hive compattati; template dei Per-User Services `Start=4`; `CldFlt`/`storqosflt`/`Ndu` disabilitati, `wcifs` su Manual; `Spooler`/`bthserv`/`LanmanServer`/`BITS`/`wuauserv` su **Manual** (funzionano, 0 MB in idle); `LargeSystemCache=0`, `PoolUsageMaximum=60`, `CrashDumpEnabled=0`; AFD `65536`, `TcpTimedWaitDelay=30`, LLMNR off; `LetAppsRunInBackground=2`, SmartScreen off, DO=0; IFEO `taskmgrâ†’Argus`, csrss IoPriority, audiodg High, Segment Heap su app Rust/dev; mouse 1:1, Flip Model, ducking audio off.
- **Adattivo al primo avvio**: `DisablePagingExecutive` solo con RAM â‰¥ 12 GB; `IoPageLockLimit` scalato a 16/32 GB; `SysMain` + Prefetcher spenti su SSD/NVMe, attivi su HDD; NVMe `IoQueueDepth=256`; `IDLESTATEMAX=1` + `PERFEPP=0` su AC Ultimate; PowerThrottling e CFG disabilitati sui tool dev; `bootux disabled`, `quietboot`, `timeout 0`.
- **Rete**: BBR2, porte dinamiche 10000â€“65535, unbind di `ms_lltdio`/`ms_rspndr`/`ms_pacer`, RSC off / RSS on, NetBIOS off, risparmio energetico PnP NIC/USB off.
- **Optimizer v34**: legge `config.json` ogni 5 s (lo scrive la GUI), SmartTrim (`EmptyWorkingSet` sulle app in background) + EcoQoS sugli helper di sistema.
- **Rust Dev Pack nel PATH**: `uv`, `uvx`, `sccache`, `eza`, `biome`, `npiperelay`, `rg`, `fd`, `bat`; `LGPO.exe` per rendere persistenti le policy; `Setup-WSL2-Docker.sh` (Docker Engine nativo in WSL2, senza Docker Desktop); Zed predefinito per i file di testo/codice, Oculante per le immagini, WezTerm nel menu contestuale.

- **`_v34.iso`**: `12.350.527.488` byte â€” SHA256 `7c9512da5f5e1e05ec3f8b3ff03483c2a2865c255255b8b4ff74c18f10ecec35`
  - **`_v34_usb8g.img`**: `6.442.450.944` byte â€” SHA256 `a649da649f504cc6ae757d4b3b76ae657579e801ad8991d83287c2194f711917`
  - VM `9002`, installazione 100% offline: `LIC=1`, `cachywin-control --verify` (come DevUser) **PASS=31 WARN=1 FAIL=0**, idle **`1267 MB` RAM, `0,86%` CPU, `60` processi, `62` servizi**, `C:` `12,87 GB`, 0 residui, nessun collegamento duplicato.

### Versione `v35` â€” Correzione dei 5 punti aperti di `v34`
Base: `_v34.iso` (stesso `install.swm`); cambiano solo script di primo avvio e verificatore.
- **Rete (bug reale di `v34`)**: `netsh int tcp set global ... loopbackfastpath=enabled` su LTSC 2024 (24H2) Ã¨ un argomento non valido e faceva fallire **l'intero comando**: in `v34` RSC restava `enabled`, i timestamp `allowed`. In `v35` ogni parametro Ã¨ un comando separato con esito nel log `V35-NetHardware.log`; Loopback Fast-Path Ã¨ rimosso (non esiste piÃ¹ su questa build) e `initialRto` resta al default `1000 ms` (il vecchio `2000` sarebbe stato peggiorativo).
- **Verificatore `cachywin-control.exe`**: il controllo "Loopback Fast-Path" (non verificabile) Ã¨ sostituito da "TCP BBR2 & Segment Coalescing" (`RSC=disabled`); titolo e riepilogo portati a `v35`. Patch a paritÃ  di lunghezza delle stringhe nell'eseguibile (la toolchain GPUI era sulla vecchia VM); sorgenti `audit.rs`/`main.rs` allineati.
- **AutoLogger ETW**: `NetCore` Ã¨ di proprietÃ  di `TrustedInstaller`, quindi in `v34` `Set-ItemProperty`/`Set-Acl` venivano negati. Nuovo `Lock-AutoLogger.ps1`: attiva `SeTakeOwnership`/`SeRestore`, prende la proprietÃ , scrive `Start=0/Enabled=0` per `NetCore`, `ReadyBoot`, `SpoolerLogger` e lascia Administrators=Full, SYSTEM=Read (reversibile).
- **NGEN**: la coda viene compilata per intero (decine di assembly, vedi `ngen.log`); il `0x80070002`/`rc=-1` arriva solo dopo l'ultimo assembly, perchÃ© il servizio di ottimizzazione .NET Ã¨ stato rimosso dal debloat. `v35` esegue un secondo passaggio di conferma e lo scrive nel log (`All compilation targets are up to date`, `rc=0`).
- **Desktop**: rimossa l'icona `Revision Tool` (resta nel menu Start, serve al playbook ReviOS); eliminati gli script orfani `V31-PostBootFinalize.ps1` e `V34-PostBootFinalize.ps1`.
- **GUI GPUI**: verificata sull'ISO installata nella sessione di `DevUser` (finestra "CachyWin Control Center", audit completo). Il `GUI_LAUNCHED=False` di `v34` dipendeva dal test via QGA in sessione SYSTEM, non dall'app.
- Limite noto: Windows rimette `ReadyBoot` a `Start=1` a ogni avvio (anche con proprietario Administrators). La sessione gira solo durante il boot e non Ã¨ attiva a desktop, quindi non pesa in idle.
- Nota: la copia di questo changelog dentro `_v35.iso` ha ancora la frase precedente su NGEN ("falso errore"); quella corretta Ã¨ la voce **NGEN** qui sopra.

- **`_v35.iso`**: `12.350.535.680` byte â€” SHA256 `7b45c7542e6b0ec6e8444d32d14d58fbdc400e71b753e2b681a079bb63fa8ff5`
  - **`_v35_usb8g.img`**: `6.442.450.944` byte â€” SHA256 `73396ef40b41379c173424eca171e9a00f84ba898d5024eee2649a6e257cf286`
  - VM `9002`, installazione 100% offline (convergenza `2419 s`) + 1 riavvio di controllo: `LIC=1`, `cachywin-control --verify` (come DevUser) **PASS=32 WARN=0 FAIL=0**, idle **`1095 MB` RAM, `0,59%` CPU, `62` processi, `65` servizi**, `C:` `12,85 GB`, AutoLogger `Start=1` = `6` (`NetCore=0` persistente), ETW attivi senza `NetCore`, Desktop senza `Revision Tool`, RSC `disabled` / timestamps `disabled` / BBR2 attivo, Hyper-V (`HvHost`, `vmms`, `vmcompute`, `HNS`) `Running`, Spooler `Manual`, GUI GPUI aperta nella sessione di DevUser.

---

## Versione `v36` â€” Manutenzione Zero-Touch, Self-Healing, Repo Git, GPUI v36 e Base Golden Image (2026-12-18/19)

Base: `_v35.iso` (identico `sources/install.swm` 3767 MiB di v34/v35). Tutto il lavoro Ã¨ versionato nel
repository Git `C:\Users\daubog44\CachyWin` (mirror Proxmox `/root/cachywin-repo`, bare `/root/cachywin.git`).

### 1. Valutazione di `v35` e gap risolti
Vedi `docs/EVALUATION_v35.md`: v35 verificava PASS=32 WARN=0 FAIL=0 (RAM idle 1084â€“1095 MB, 62â€“63 processi,
65 servizi, C: 12,85 GB) ma mancavano: repository Git, manutenzione periodica/self-healing, drift audit,
esito manutenzione nella GPUI, policy WU/Edge/SystemRestore complete, pipeline golden image, verifica e
changelog allineati.

### 2. Manutenzione nel tempo e Self-Healing (nuovi)
- `CachyWin-Maintenance.ps1` + task **`CachyWin-Maintenance`** (domenica 03:30, SYSTEM highest,
  RunOnlyIfIdle 10 min / wait 2 h, StartWhenAvailable, IgnoreNew, limit 2 h):
  `dism /Online /Cleanup-Image /StartComponentCleanup`, pulizia `SoftwareDistribution\Download`, Temp,
  archivi CBS >14 gg, `Optimize-Volume -ReTrim` su C:, cap log System/Application a 8 MB, riapplica LGPO,
  **drift audit** contro `C:\ProgramData\CachyWin\golden-state.json` (servizi running, task non-Microsoft,
  driver kernel, minifilter). Scrive `C:\ProgramData\CachyWin\maintenance-last.json`,
  `maintenance-history.log`, `C:\Windows\Logs\CachyWin-Maintenance.log`.
- `CachyWin-SelfHeal.ps1` + task **`CachyWin-SelfHeal-WU`** (trigger evento System log
  `Microsoft-Windows-WindowsUpdateClient` Event ID **19** e **43**, SYSTEM highest): riapplica 14 policy
  registry + LGPO, ripristina `Start` dei servizi di tuning se alterati, ri-blocca AutoLogger
  `NetCore/ReadyBoot/SpoolerLogger`; scrive `selfheal-last.json` e `CachyWin-SelfHeal.log`.
- Golden snapshot creato da `V36-PostBootFinalize.ps1` step [10/11] (servizi, task, driver, minifilter).

### 3. Hardening anti-drift / Windows Update / Edge / System Restore
- `WindowsUpdate`: `ExcludeWUDriversInQualityUpdates=1` (nome corretto; mantenuto alias singolare),
  `TargetReleaseVersion=1`, `ProductVersion="Windows 11"`, `TargetReleaseVersionInfo="24H2"`,
  `UpdateNotificationLevel=2`, `AU\NoAutoUpdate=0`, rimosso `DisableWindowsUpdateAccess`.
- `EdgeUpdate`: `DoNotUpdateToEdgeWithChromium=1`, `InstallDefault=0`, `UpdateDefault=0`; rimossi
  `MicrosoftEdgeUpdateTaskMachineCore/UA`.
- `SystemRestore`: `DisableSR=1` + `vssadmin delete shadows /all /quiet`; `DisableWpbtExecution=1`;
  `PreventDeviceMetadataFromNetwork=1`; `SearchOrderConfig=0`; `MaximumTunnelEntries=0`; `mftzone 2`;
  event log cap 8 MB (`wevtutil sl`).
- Tutte le policy sono in `cachywin_lgpo.txt` riapplicato da manutenzione e self-heal.

### 4. CachyWin Control Center v36 (Rust + GPUI 0.2.2, ricompilato da sorgente)
- Nuova card Dashboard **"Manutenzione Zero-Touch & Self-Healing (v36)"**: ultimo task settimanale
  (status, data, MB recuperati, durata), drift vs golden, prossima esecuzione, ultimo self-heal WU con
  servizi ripristinati + pulsanti **Esegui Manutenzione Ora** e **Esegui Self-Heal Ora**.
- CLI `--verify`: intestazione v36, riga riepilogo Manutenzione, 4 nuovi check ("Manutenzione & Self-Healing":
  task settimanale, task self-heal, ultimo drift audit, policy WU/Edge/SystemRestore) â†’ 36 check totali.
- Binario ricompilato con MSVC Build Tools + Rust in VM 9002 (6 GB RAM per il link LTO), sorgenti in repo.

### 5. Repository Git, AGENTS.md e pipeline di rilascio
- `C:\Users\daubog44\CachyWin`: `iso/` (build-v36.sh, verify-v36.sh, assets), `control/cachywin-control/`,
  `golden/`, `scripts/release.sh` + `run_v36_e2e.sh`, `docs/` (EVALUATION_v35, V36_RELEASE_NOTES,
  MAINTENANCE, BASELINE_VS_STANDARD), `releases/manifest.json`, `archive/v35/`, `AGENTS.md`, `CHANGELOG.md`.
- `AGENTS.md`: regola permanente di aggiornare sempre anche app GPUI e verificatore a ogni release.

### 6. Golden Image pipeline (`golden/`)
- `capture-golden.ps1` (Sysprep generalize dentro VM Audit Mode), `capture-wim.sh` (`wimlib-imagex capture`
  LZX da VM spenta), `build-golden-iso.sh` (split `install.swm` 3800 MiB + xorriso + USB img), README.

### 7. Artefatti e verifica v36
- `_v36.iso` e `_v36_usb8g.img`: dimensione e SHA256 esatti in `releases/manifest.json` / `docs/V36_RELEASE_NOTES.md`.
- `cachywin-control.exe` v36: 3.826.176 byte â€” SHA256 `c74bebf9abdc6aec8e152b8eae691ff33ea4b0177bf2989798fe45a8637ce67a`
- VM 9002, installazione pulita 100% offline (attivazione automatica offline): convergenza 2399 s; verifica come DevUser
  **PASS=36 WARN=0 FAIL=0** (RAM 1102/4028 MB con SSH attivo, 66 processi, 66 servizi, C: 12.85 GB);
  `CachyWin-Maintenance` eseguito: `status=ok` (13.7 s), DISM StartComponentCleanup rc=0, TRIM ok, LGPO rc=0,
  drift `+0 svc/+0 task/+0 drv/+0 flt`; `CachyWin-SelfHeal-WU` eseguito: `status=ok` (1.9 s), 14/14 policy riapplicate,
  LGPO rc=0, AutoLogger ri-bloccati; task persistono dopo reboot; idle post-reboot 1079 MB RAM / 63 processi / 66 servizi; verifica post-reboot PASS=36 WARN=0 FAIL=0.
