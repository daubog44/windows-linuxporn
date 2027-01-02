# CachyWin

**Windows 11 IoT Enterprise LTSC 2024 — ISO custom in stile *Linuxporn***

[![CI](https://github.com/daubog44/windows-linuxporn/actions/workflows/ci.yml/badge.svg)](https://github.com/daubog44/windows-linuxporn/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/daubog44/windows-linuxporn?display_name=tag&sort=semver)](https://github.com/daubog44/windows-linuxporn/releases)

CachyWin è una ISO di **Windows 11 IoT Enterprise LTSC 2024** rifinita come un desktop Linux ben *riciato*:
sessione **senza Explorer** (barra Smooth + `cachywin-shell`), un centro di controllo scritto in Rust
(**Orbit**), decine di app offline con SHA-256, dieci temi e quattordici sfondi 4K, `dotfiles` applicabili
con un comando, strumenti da sviluppo pronti all'uso e aggiornamenti firmati. Tutto si installa **100% offline**.

> Progetto personale, non commerciale, per i PC e le VM di laboratorio del proprietario. La ISO deve restare
> **universale**: funziona su PC reali e su macchine virtuali, senza hardcoding specifico.

![Desktop CachyWin — Fluent Dark](docs/screenshots/v43-desktop.png)

---

## Punti forti

Tutte le caratteristiche della ISO, dalla v1 a oggi.

**Base e installazione**
- **Windows 11 IoT Enterprise LTSC 2024** (24H2) alleggerito (MicroWin/ReviOS) con debloat profondo: niente Edge, OneDrive, Teams, Xbox, Photos, Defender, Store, WMP legacy, telemetria e decine di task inutili.
- **Installazione 100% offline e senza domande**: partizionamento GPT, account locale, nessun OOBE/account Microsoft/BitLocker; ISO ibrida UEFI+BIOS; **netinstall** con mirror firmato Ed25519 (LAN, GitHub, mirror globale) e **ISO completa** universale.
- **Attivazione offline**: l'immagine porta in `sources/oem/` l'helper di attivazione offline del proprietario (`oem.ps1` + `pkg/oem-provision.exe`), eseguito al primo avvio; la licenza è applicata localmente tramite il Software Protection Platform di Windows — nessuna rete, nessun account, nessun KMS. Esito atteso e verificato: `LicenseStatus=1`.
- **Driver installati offline durante il setup**: Wi-Fi MediaTek MT7925/MT7927, Qualcomm WCN685x, Realtek 8821CE/8822CE; Bluetooth Qualcomm QCA61x4A/WCN785x; LAN Realtek 8111/8125/8126; VirtIO completo per le VM. Nell'immagine anche Intel Wi-Fi 24.90 (AX201, AX210, AX211, BE200, BE201) e Realtek RTL8852AE. Il supporto Wi-Fi dipende anche dal modello di PC; dettagli e lacune in [Driver](docs/DRIVERS.md). **In v47**, integrati nella build e non ancora provati sui dispositivi: MediaTek MT7921/MT7922, Realtek 8852BE/8851BE/8852CE/8922AE, Qualcomm WCN785x, LAN Intel I225/I226/I219 e Marvell AQC, Intel VMD in WinPE. I driver video arrivano da Windows Update.
- **Universalità**: nessun percorso/IP/NAS cablato; Wi-Fi, VirtIO, Hyper-V/WSL2/Docker, stampa, Bluetooth, SMB e anti-cheat compatibili; manutenzione settimanale e self-heal automatici.

**Shell, scrivania e finestre**
- **Sessione *Smooth hybrid* senza Explorer**: Smooth (barra, Start, Alt+Tab, quick settings, mixer per-app, appunti Win+V, screenshot) + `cachywin-shell` (sfondo, icone desktop trascinabili con menu, Win+E/D/I/P, Win+P, always-on-top, watchdog con fallback Explorer). Niente WinRust topbar né doppioni.
- **GlazeWM** per il tiling (bordi, gap, floating, workspace), con scorciatoie coordinate e Always-on-Top che convive col tiling.
- **Scrivania pulita**: nessuna scorciatoia app sul desktop (sono nel menu Start e nei **pin della barra Smooth**: RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit, Impostazioni); sul desktop restano solo **`Dev`** (cartella neutra, collegabile a qualsiasi disco/NAS con l'helper Orbit) e **`Backup`**.

**Orbit (hub di controllo, Rust+GPUI)**
- **Orbit 0.48** (ex CachyWin Control): Dashboard, Ottimizzazioni con undo/rollback (incluse preferenza GPU, HAGS, MPO), Aggiornamenti (con aria2, scorciatoie a Windows Update e App predefinite), Backup, Temi/Estetica, Pulizia & Disco, Avvio & Servizi (con la lista dei programmi che usano più memoria adesso), **Sicurezza** (firewall per profilo via INetFwPolicy2, app consentite, stato antivirus, Secure Boot/VBS; nessun antivirus di terze parti), Scorciatoie, Diagnostica/Log, Sviluppo/NAS, GPU/Vulkan (con backup/ripristino driver), Awake. Le ottimizzazioni per i giochi sono statiche e sempre attive (nessuna pagina «Game Mode»).
- CLI completa (`orbit --verify`, `--json`, tweak, backup, updater, `--dev-link`, ecc.); `cachywin-control.exe` resta come alias identico.

**App e strumenti offline**
- **File manager**: **RustyFiles** (DirectLook con Spazio, rinomina in blocco, anteprime, archivi) al posto di Explorer; **Argus** task manager, **DigUp** ricerca semantica, **Oculante** immagini, **Zed** editor, **WezTerm** terminale, **Helium** browser.
- **Helium leggero (v48)**: link, menu Start, pin di Smooth e Alt+B aprono Helium tramite `cachywin-helium.exe`, che riduce la cache avanti/indietro a una pagina e, fino a 8 GB di RAM, limita i processi delle pagine; l'estensione **cachywin-tab-sleeper** scarica le schede ferme da 15 minuti (salvo audio, notifiche o testo non salvato). Build ufficiale aggiornabile da sola; canale `cachy` (build propria) opzionale con rollback (`CachyWin-Helium.ps1`). **v49**: dopo ogni aggiornamento ufficiale di Helium il collegamento Start torna da solo al launcher, al primo accesso o al primo link aperto.
- **WinRust** (6 componenti): **rust-search** (ricerca NTFS Alt+Spazio/Win+R), **rust-settings** (Win+I), **wiztree**, **wintools** (Blocco note predefinito per i testi), **debloat**, **purge**.
- **App offline verificate SHA-256**: Smooth, Starship, RustyFiles, Screenbox (audio/video), NanaZip, PDFgear, FluentWeather, **FluentInfo**, LosslessCut, LocalSend, Upscayl, Filee (+ motori FFmpeg/LibreOffice/Ghostscript/Pandoc/calibre), Text-Grab, Krokiet, FluentCleaner, RustDesk, UniGetUI, Obsidian, **Heronite** (launcher giochi Steam/Epic/GOG/Xbox, unica app gaming), Windows App Runtime, Claude Code, RTK, GitHub CLI, ecc.
- **UniGetUI come negozio** (winget/Scoop/Chocolatey/pip/npm/cargo) senza Microsoft Store; aggiornamenti di sistema con **Orbit updater firmato Ed25519** (check settimanale, apply, dry-run, rollback, repair, catalogo App Store offline).

**Sviluppo e Claude Code**
- **Claude Code 2.1.358** preinstallato offline (nessuna credenziale inclusa), **RTK 1.4.0** per comprimere l'output dei comandi (hook nativo), **GitHub CLI**, plugin/skill ufficiali offline e `CLAUDE.md`; **Starship** attivo in tutte le console; **Git, Node.js, Python, uv, sccache, rg, fd, bat, eza** e helper Rustup.
- **Dotfiles** versionati e applicabili con `CachyWin-Dotfiles.ps1` (copia, export, import, ripristino): WezTerm, Zed, Starship, GlazeWM, Smooth, PowerShell, RustyFiles, Filee, Claude Code, gitconfig.

**Estetica**
- **10 temi** (default **Fluent Dark + vetro**, Liquid Glass/Oxid, Minimal, Tokyo Night, Catppuccin Mocha/Macchiato, Rosé Pine, Aurora, Brace, Chiaro) e **14 sfondi 4K** originali; palette ricavata dal proprio sfondo; icon pack/cursore e menu desktop curati; Smooth con pannelli flottanti/vetro; branding ISO coerente.

**GPU, Vulkan e prestazioni**
- **GPU-first**: preferenza Windows "Prestazioni elevate" impostata per le app grafiche; **Vulkan Runtime + Mesa lavapipe** come fallback automatico; **Upscayl** funzionante anche in VM; HAGS/MPO, MSI mode, IRQ tuning, NVIDIA tweaks; driver vendor guidati da Orbit/Windows Update/UniGetUI.
- **Poca RAM e pochi processi**: ~840 MB a riposo (VM da 4 GB) con sessione senza Explorer; SysMain con Memory Compression, prefetch adattivo SSD/HDD, ~50 task disattivati, servizi inutili spenti e on-demand, **WSL on-demand** (`autoMemoryReclaim=gradual`, spegnimento automatico), LZX sulle app, disco compatto, rete CUBIC, tuning PowerShell/WezTerm, tweak kernel/BCD e storage/network misurati e annullabili.

**Backup, sicurezza, note**
- **Backup a due livelli**: Veeam Agent Free (immagine + recovery bare-metal) e Backrest/restic on-demand (web UI che si spegne da sola solo senza operazioni attive, backup giornalieri con task); Veeam B&R CE documentata.
- **Obsidian** per le note, con **guida NAS come fonte primaria** per codice e vault (`docs/DEV_NAS.md`, `docs/NOTES.md`); nessuna sincronizzazione preconfigurata.
- Base pulita: policy LGPO + self-heal, Windows Update funzionante e bloccato alla release 24H2, Secure Boot/UEFI, niente Store né telemetria.

Changelog completo: [`CHANGELOG.md`](CHANGELOG.md).

## Screenshot

| Fluent Dark | Rosé Pine | Sfondi inclusi |
|---|---|---|
| ![Desktop](docs/screenshots/v43-desktop.png) | ![Rosé Pine](docs/screenshots/v43-rose-pine.png) | ![Sfondi](docs/screenshots/v43-wallpapers.png) |

## Download e verifica

Dalla v45 ci sono **tre immagini**, senza doppio payload (vedi [`docs/IMAGES.md`](docs/IMAGES.md)):
- **immagine raw USB** (`raw`, `CachyWin-vNN.img`): GPT + unica partizione FAT32 con tutto il payload, da scrivere direttamente su chiavetta;
- **ISO9660 standard** (`iso`): la ISO ibrida UEFI+BIOS senza la partizione FAT32 appesa, per DVD/VM/Ventoy;
- **netinstall** (`net`, ~830 MB): richiede il mirror `netinstall-vNN` (o la rete/LAN configurata).

**Dove si scaricano.** Sulle **[Release GitHub](https://github.com/daubog44/windows-linuxporn/releases)** è
pubblicata **solo la netinstall** `CachyWin-vNN-net.iso` (più `SHA256SUMS.txt` e `download-release.sh`), con il
mirror nella release `netinstall-vNN`. Le **immagini complete `raw` (.img) e `iso` (.iso)** sono troppo grandi per
GitHub e sono pubblicate **fuori da GitHub** (Internet Archive / host del proprietario); dimensioni e **SHA-256
reali** di tutte e tre le immagini sono in [`releases/manifest.json`](releases/manifest.json).

Modo più semplice — lo script scarica (`aria2`, ripiego `curl`) e **verifica lo SHA-256** da solo:

```bash
# netinstall: scarica e verifica dalla Release GitHub
bash scripts/download-release.sh vNN net        # netinstall (CachyWin-vNN-net.iso)
# raw/iso complete: dall'host indicato (non su GitHub); verifica con il manifest
bash scripts/download-release.sh vNN raw        # immagine raw USB (.img)
bash scripts/download-release.sh vNN iso        # ISO9660 standard universale
bash scripts/download-release.sh --list vNN      # varianti e sorgenti
```

A mano, confronta con l'hash del manifest:

```bash
sha256sum CachyWin-vNN.img            # confronta con releases/manifest.json
```

Scrittura del supporto: la ISO completa (~7,7 GB) va su DVD, VM o **Ventoy**; l'immagine **raw USB**
(`.img`, ~8,0 GB) si scrive con `dd`/Rufus su una chiavetta da **16 GB** (oppure usare Ventoy/ISO su
disco). La netinstall è piccola e si scrive su chiavetta da 2 GB.

## Requisiti

- **RAM:** 4 GB (consigliati 8+). **Disco:** ~16 GB usati dopo l'installazione.
- **USB:** chiavetta da **32 GB** per l'immagine completa (`iso` ~7,7 GB / `raw` ~8,0 GB) o 2 GB per la netinstall.
- **CPU:** x64 con SSE4.2 e POPCNT (Intel Core di prima generazione o AMD Bulldozer/Jaguar e successive): senza, Windows 11 24H2 non si avvia. Non esiste una versione ARM64 ([studio](docs/ARM64.md)).
- **Portatili Intel dall'11ª generazione:** se il setup non vede il disco, disattivare VMD/RST nel BIOS (modalità AHCI/NVMe) **prima** di installare; su un PC con un Windows già presente può impedirne l'avvio. Dalla v47 il driver Intel VMD è caricato in WinPE, ma non è ancora stato provato su un PC reale: fino ad allora vale questo consiglio.
- **Firmware:** UEFI, Secure Boot supportato. **Installazione 100% offline** (nessun account, nessuna rete).
- Variante **netinstall**: rete cablata + mirror (LAN o GitHub).

## Struttura del repository

| Percorso | Contenuto |
|---|---|
| `iso/` | build/verify ISO (`build-v36.sh`, `verify-v36.sh`) + payload (`assets/` → `sources/$OEM$/$1/`) |
| `control/cachywin-control/` | sorgente di **Orbit** (Rust + GPUI): centro di controllo e CLI `--verify` |
| `control/cachywin-shell/` | shell di sessione: sfondo, icone, scorciatoie, sorveglianza di Smooth |
| `golden/` | pipeline golden image (solo test interno; non pubblicata) |
| `scripts/` | release, sync, e2e, pubblicazione aggiornamenti/netinstall, download delle Release |
| `dotfiles/` | temi, sfondi e configurazioni applicabili con `CachyWin-Dotfiles.ps1` |
| `docs/` | documentazione tecnica, roadmap, baseline vs ISO standard |
| `releases/manifest.json` | versioni, dimensioni, SHA-256, metriche E2E |

## Build e CI

La build gira su host Linux (Proxmox). In sintesi:

```bash
bash scripts/fetch-apps.sh      # scarica e verifica le app incluse (fuori da git)
bash scripts/release.sh v45     # build immagini (raw/ISO/netinstall), verify, manifest, commit/tag
```

La **CI** (`.github/workflows/`) su ogni push/PR: `bash -n` di tutti gli script, parsing dei `.ps1` con `pwsh`,
validazione dei JSON (manifest, cataloghi), controllo del manifest della versione, *secret scan*, e build/test
Rust dei crate (`cargo test`). Il workflow **release** parte sul tag `v*`, genera `SHA256SUMS.txt`, estrae le
note dal changelog e crea/aggiorna la Release.

## Documentazione

[Barra e scrivania](docs/SHELL.md) · [App incluse](docs/APPS.md) · [Scorciatoie](docs/SHORTCUTS.md) ·
[Aggiornamenti](docs/UPDATES.md) · [Backup](docs/BACKUP.md) · [Servizi](docs/SERVICES.md) ·
[Manutenzione](docs/MAINTENANCE.md) · [Cartella Dev e NAS](docs/DEV_NAS.md) · [Note Obsidian](docs/NOTES.md) ·
[WinRust](docs/WINRUST.md) · [Claude Code](docs/CLAUDE_CODE.md) · [Driver](docs/DRIVERS.md) · [GPU e Vulkan](docs/GPU_VULKAN.md) · [RAM](docs/RAM.md) · [Stampante PDF](docs/PRINT_TO_PDF.md) ·
[Sicurezza](docs/SECURITY.md) · [Giochi](docs/GAMING.md) · [Store e Scoop](docs/STORE.md) ·
[Processi a riposo](docs/IDLE_PROCESSES.md) · [Immagini (raw/iso/net)](docs/IMAGES.md) ·
[Netinstall](docs/NETINSTALL.md) · [Dotfiles](dotfiles/README.md) · [Prova su PC reale](docs/PHYSICAL_PC_TEST.md) ·
[Differenze dalla ISO standard](docs/BASELINE_VS_STANDARD.md) · [Inventario funzioni](docs/FEATURES.md) · [Piano v47](docs/V47_PLAN.md) · [Browser Helium](docs/BROWSER.md) · [Build di Helium](docs/HELIUM_BUILD.md) · [Piano v48](docs/V48_PLAN.md) · [Piano v49](docs/V49_PLAN.md) · [RAM delle app](docs/APP_RAM.md) · [ARM64](docs/ARM64.md) · [LiberNT](docs/LIBERNT.md) · [Roadmap](docs/ROADMAP.md)

## Crediti

I componenti di terze parti restano dei rispettivi titolari con le loro licenze: la base Windows 11 IoT Enterprise
LTSC 2024 (Microsoft), i layer MicroWin/ReviOS, e tutte le app incluse (Smooth, Starship, RustyFiles, UniGetUI,
Upscayl, Obsidian, Veeam, Backrest, Claude Code, GitHub CLI, FluentInfo, aria2 (GPL-2.0+), …). La cartella `iso/assets/oem/` è
dell'autore e resta di sua proprietà. CachyWin non è affiliato né sponsorizzato da Microsoft.

> *EN — CachyWin is a riced Windows 11 IoT Enterprise LTSC 2024 custom ISO: Explorer-less Smooth session,
> a Rust/GPUI control center (Orbit), offline apps, themes & dotfiles, Vulkan, and a signed updater. Fully
> offline install. Three images: raw USB image, standard ISO9660 and netinstall. The GitHub Release ships the
> netinstall only; the full raw/iso images are hosted externally and listed in `releases/manifest.json`. Verify
> with `SHA256SUMS.txt` / the manifest hashes or `scripts/download-release.sh`.*
