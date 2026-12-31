# CachyWin — inventario completo e veritiero delle feature

> Documento sorgente per il README e per rispondere alla domanda del proprietario:
> *"cosa c'e' davvero vs cosa dire"*. Ogni voce e' tratta dal codice reale nel repository
> (`iso/assets/**`, `control/**`, `docs/**`, `CHANGELOG.md`). Dove una feature e' **prevista ma
> non ancora implementata** o **non ancora testata su hardware reale**, e' marcata esplicitamente.
> Base: Windows 11 IoT Enterprise LTSC 2024 x64 (build 26100, 24H2) + layer MicroWin/ReviOS, poi
> tutte le modifiche CachyWin v12 -> v46. Aggiornato per la ricerca v47 (2026-12-29).

Non descritta qui: la cartella `sources/oem/`, documentata a parte in `docs/OEM_FOLDER.md`.

Legenda stato:
- **[reale]** implementato e nel payload della ISO oggi.
- **[reale, non testato HW]** implementato, validato su VM 9002, **mai** su PC fisico con la feature attiva.
- **[da v47]** non presente oggi, proposto per v47 (vedi `docs/V47_PLAN.md`).

---

## 1. Base, immagini e installazione

- **[reale]** Base **Windows 11 IoT Enterprise LTSC 2024** (24H2, build 26100), alleggerita con layer
  MicroWin/ReviOS 26.10 e debloat profondo lato hive offline. Supporto fino al **2034** (LTSC).
- **[reale]** Installazione **100% offline e senza domande**: partizionamento GPT automatico, account
  locale `DevUser` (admin), autologon, **nessun OOBE / account Microsoft / BitLocker**, OpenSSH Server
  su porta 22. Unattend generato a runtime da `sources\oem\prep.cmd` + `tpl_*.part`.
- **[reale]** **Tre artefatti** (dalla v45, `docs/IMAGES.md`), senza doppio payload:
  - `raw` `.img` — GPT + unica partizione FAT32 con tutto il payload (USB 32 GB).
  - `iso` — ISO9660 ibrida UEFI+BIOS, senza FAT32 appesa (DVD/VM/Ventoy/Rufus).
  - `net` — netinstall (~830 MB), richiede mirror `netinstall-vNN` (LAN/GitHub).
- **[reale]** `install.esd` solido (wimlib), `efisys_noprompt.bin` (zero "premi un tasto"), GRUB
  chainloader UEFI, cdboot Microsoft per la ISO9660 pura.
- **[reale]** Pubblicazione: la **Release GitHub porta solo la netinstall** + `SHA256SUMS.txt` +
  `download-release.sh`; `raw`/`iso` complete fuori da GitHub (Internet Archive), con hash in
  `releases/manifest.json`. Download multi-connessione con **aria2** (`bin/aria2c.exe`, GPL-2.0+),
  ripiego curl/BITS, verifica SHA-256.
- **[reale]** CI (`.github/workflows/`): `bash -n`, parsing `.ps1` con `pwsh`, validazione JSON,
  secret scan, `cargo test`; workflow release sul tag `v*`.

## 2. Driver preinstallati (dettagli in `docs/DRIVERS.md`)

Contenuto verificato nella ISO v46 e nel mirror netinstall v46.

- **[reale]** `C:\Drivers_Extra`, installato **offline durante il setup** con `pnputil /add-driver /subdirs /install` e poi rimosso:
  - **Wi-Fi**: MediaTek MT7925/MT7927 (Wi-Fi 7), Qualcomm WCN685x (Wi-Fi 6E), Realtek 8821CE/8822BE/8822CE/8723DE (Wi-Fi 5);
  - **Bluetooth**: Qualcomm QCA61x4A e WCN785x (le cartelle si chiamano "WiFi5" e "WiFi7" ma contengono solo il Bluetooth);
  - **LAN**: Realtek 8111/8168/8125/8126;
  - **macchine virtuali**: 14 driver VirtIO/QEMU (rete, disco, video, balloon, seriale, viofs e altri).
- **[reale]** Nell'immagine Windows: Intel Wi-Fi **24.90.0.3** (AX201, AX210, AX211, BE200, BE201, 9560), Realtek RTL8852AE e i driver
  Microsoft per Intel dal 4965 all'AX200, Atheros AR9xxx/QCA6174/QCA9377, Broadcom, Ralink.
- **Limite**: gli INF Wi-Fi vendor elencano i modelli di PC (`SUBSYS`). Un chip supportato puo' non esserlo su un portatile non elencato.
- **[da v47]** Mancano **Intel VMD** (disco invisibile al setup se attivo nel BIOS), MediaTek MT7921/MT7922, Realtek
  8852BE/8851BE/8852CE/8922AE, Wi-Fi WCN785x, LAN Intel I226. Pacchetti scelti in `iso/drivers-pack.json`, non ancora nella ISO.
- **[ramo v47, non testato in VM]** `CachyWin-Drivers.ps1`: report dei dispositivi senza driver e installazione di un pack.

## 3. GPU, Vulkan e prestazioni grafiche (vedi `docs/GPU_VULKAN.md`)

- **[reale]** **Nessun driver GPU di vendor preinstallato.** CachyWin usa: driver inbox / *Microsoft
  Basic Display Adapter* come base, **Windows Update** per il driver WDDM vero, e lascia all'utente
  l'installazione vendor (AMD/NVIDIA/Intel) guidata da Orbit.
- **[reale]** `CachyWin-GpuVulkan.ps1` (primo avvio, settimanale, dopo WU):
  - rileva schede via `Win32_VideoController` (VEN/DEV -> AMD/NVIDIA/Intel) e driver "di base";
  - installa il **loader Vulkan LunarG** (`vulkan-1.dll`) se manca;
  - **interroga Vulkan** per i dispositivi reali (i driver recenti non si annunciano in
    `Khronos\Vulkan\Drivers`);
  - attiva **Mesa lavapipe** (Vulkan software) come ripiego se nessuna scheda ha Vulkan, e lo spegne
    appena arriva un driver vero;
  - loader e lavapipe verificati con gli SHA-256 del catalogo prima di attivarli (v47);
  - `-TestUpscale` prova Upscayl davvero.
- **[reale]** **GPU-first**: preferenza Windows *Prestazioni elevate*
  (`HKCU\...\DirectX\UserGpuPreferences`, `GpuPreference=2;`) impostata al primo avvio per ~15 app
  grafiche (WezTerm, Zed, Helium, Smooth, Screenbox, Upscayl, Oculante, PDFgear, RustyFiles, Filee,
  LosslessCut, Obsidian, RustDesk, Orbit).
- **[reale]** HAGS (`HwSchMode=2`), MPO toggle, TDR 10 s, MSI mode, IRQ tuning, NVIDIA tweaks `.nip`.
- **[reale, non testato HW]** HAGS/MPO e l'accelerazione reale **non** sono misurabili su VM 9002
  (solo *Microsoft Basic Display Adapter*). Su HP 255 G8 (AMD iGPU 1002:164C) risultano accelerati
  Helium (3D/video) e Zed (3D). Vulkan 1.2 presente col driver AMD 2021.
- **[reale]** Stato in `C:\ProgramData\CachyWin\gpu-last.json`; `vulkaninfo.exe` in `Program Files\Vulkan\runtime`.

## 4. Shell, scrivania e finestre

- **[reale]** Sessione **Smooth hybrid, senza Explorer**: **Smooth 0.5.0** (barra a isole, Start+ricerca,
  Alt+Tab, quick settings, mixer per-app, appunti Win+V, screenshot Win+Shift+S/PrintScreen) +
  **`cachywin-shell`** 0.4.x (Winlogon Shell: sfondo, icone desktop trascinabili con menu, Win+E ->
  RustyFiles, Win+R -> rust-search, Win+D/I/P, always-on-top, watchdog con fallback Explorer).
- **[reale]** **GlazeWM** v3.10.1 per il tiling (bordi, gap, floating, workspace), avviato a ogni logon.
- **[reale]** **Scrivania pulita**: nessuna scorciatoia app sul desktop; app nei **pin della barra
  Smooth** (RustyFiles, WezTerm, Zed, Helium, Heronite, Orbit, Impostazioni) + Start; sul desktop solo
  `Dev` (cartella neutra collegabile a disco/NAS) e `Backup`.
- **Nota**: la WinRust topbar e la modalita' "explore/rollback" sono state **ritirate** (v44); non esistono
  piu' nel payload.

## 5. Orbit — hub di controllo (Rust + GPUI)

- **[reale]** **Orbit 0.46** (`control/cachywin-control`, binario `orbit.exe`; `cachywin-control.exe`
  copia identica). Pagine: Dashboard, Ottimizzazioni (con undo/rollback: GPU pref, HAGS, MPO),
  Aggiornamenti (aria2, scorciatoie a Windows Update e App predefinite), Backup, Temi/Estetica, Pulizia
  & Disco, Avvio & Servizi (con i programmi che usano piu' memoria adesso), **Sicurezza** (firewall per
  profilo via `INetFwPolicy2`, app consentite, stato AV, Secure Boot/VBS; nessun AV di terze parti),
  Scorciatoie, Diagnostica/Log, Sviluppo/NAS, GPU/Vulkan (backup/ripristino driver), Awake.
- **[reale]** Dashboard mostra **ultimo esito manutenzione settimanale**
  (`C:\ProgramData\CachyWin\maintenance-last.json`), drift, prossima esecuzione, ultimo self-heal.
- **[reale]** CLI `orbit --verify [--json --out f]`, tweak, backup, updater, `--dev-link`.
- **[reale]** Ottimizzazioni gaming **statiche e sempre attive** (nessuna pagina "Game Mode").

## 6. App e strumenti offline (catalogo `appstore-catalog.json`, SHA-256)

- **[reale]** **File/sistema**: RustyFiles (file manager, DirectLook, rinomina in blocco, archivi),
  **Argus** (task manager, IFEO su taskmgr), **DigUp** (ricerca semantica), **Oculante** (immagini),
  **Zed** (editor), **WezTerm** (terminale), **Helium** (browser, default http/https/pdf).
- **[reale]** **WinRust** (6 componenti): rust-search (Alt+Spazio/Win+R), rust-settings (Win+I), wiztree, wintools (Blocco note),
  debloat, purge. `photoview` tolto nella v46: doppione di Oculante.
- **[reale]** **App dal catalogo offline** (`docs/APPS.md`): Smooth, Starship, Screenbox (audio/video),
  NanaZip, PDFgear, FluentWeather, **FluentInfo**, LosslessCut, LocalSend, Upscayl, Filee
  (+ motori FFmpeg/LibreOffice/Ghostscript/Pandoc/calibre), Text-Grab, Krokiet, FluentCleaner, RustDesk,
  UniGetUI, Obsidian, **Heronite** (launcher giochi Steam/Epic/GOG/Xbox, unica app gaming), Windows App Runtime.
- **[~]** Camera/Orologio/Registratore vocale: pacchetti Store CDN **scaricati e verificati**,
  integrazione nella ISO **rinviata alla fase VM v46** (vedi `docs/V46_PLAN.md`).
- **[reale]** **UniGetUI** come negozio (winget/`pinget`, Scoop portable offline, pip/npm/uv/cargo);
  **Microsoft Store assente**.

## 7. Sviluppo e Claude Code

- **[reale]** **Claude Code 2.1.358** preinstallato offline (nessuna credenziale), **RTK 1.4.0** (hook
  nativo per comprimere l'output comandi), **GitHub CLI**, plugin/skill ufficiali offline
  (`frontend-design`, `code-simplifier`, `commit-commands`, `feature-dev`), `CLAUDE.md`.
- **[reale]** **Starship** attivo in tutte le console (PowerShell/WezTerm/Git Bash).
- **[reale]** Toolchain: Git, Node.js, Python 3.14, uv/uvx, sccache, rg, fd, bat, eza, biome,
  npiperelay; helper Rustup. WSL2/Docker: feature pre-abilitate, `.wslconfig` dinamico con
  `autoMemoryReclaim=gradual`/`sparseVhd=true`, WSL on-demand.
- **[reale]** **Dotfiles** versionati (`CachyWin-Dotfiles.ps1`): WezTerm, Zed, Starship, GlazeWM, Smooth,
  PowerShell, RustyFiles, Filee, Claude Code, gitconfig.

## 8. Estetica

- **[reale]** **10 temi** (`iso/assets/windows/themes/`): default *Fluent Dark + vetro*, Liquid Glass,
  Minimal mono, Tokyo Night, Catppuccin Mocha/Macchiato, Rose Pine, Aurora, Brace, Chiaro.
- **[reale]** **14 sfondi 4K** (`iso/assets/windows/wallpapers/`); palette ricavata dallo sfondo;
  pannelli flottanti/vetro in Smooth; branding ISO coerente.

## 9. Prestazioni, kernel, memoria

- **[reale]** Kernel/BCD: `Win32PrioritySeparation=38`, `GlobalTimerResolutionRequests`, `ThreadDpcEnable`,
  `DistributeTimers`, `IRQ8Priority`, `PowerThrottlingOff`, `tscsyncpolicy enhanced`,
  `disabledynamictick yes`, `hypervisorlaunchtype auto` + `vsmlaunchtype off` + `DISABLE-VBS`.
- **[reale]** Memoria: **Memory Compression + PageCombining ON** (MMAgent via `CachyWin-MemoryProfile.ps1`),
  SysMain Automatic, prefetch adattivo (0 su SSD/NVMe/virtuale, 2 su HDD), pagefile dinamico
  `1024 MB -> RAM` (clamp 4-16 GB).
- **[reale]** `CachyWin-Optimizer.exe` (Rust, ~1 MB privati): timer 0.5 ms, SmartTrim, EcoQoS,
  Ultimate Performance con la corrente.
- **[reale]** Storage: StorNVMe tuning, CompactOS XPRESS4K, NTFS (disablelastaccess, disable8dot3,
  memoryusage=2), LZX sulle cartelle statiche delle app.
- **[reale]** Rete: CUBIC (dalla v41, BBR2 rompeva il localhost su 24H2), RSC off/RSS on, NIC hardware
  tuning, `.wslconfig` mirrored.
- **[reale]** ~45-50 task pianificati disattivati, servizi inutili spenti/on-demand (`docs/SERVICES.md`).
- **[reale]** **RAM a riposo ~840 MB** (VM 9002 da 4 GB, desktop aperto, 5 minuti dopo l'avvio); ~57 processi, ~60 servizi.
  Vedi `docs/RAM.md` e `docs/IDLE_PROCESSES.md`.

## 10. Manutenzione, self-heal, update

- **[reale]** Task settimanale `CachyWin-Maintenance` + event-driven `CachyWin-SelfHeal-WU` (Event 19/43):
  golden snapshot, drift audit, re-apply LGPO/policy, cleanup DISM/temp/CBS, TRIM, log cap 8 MB.
- **[reale]** **`CachyWin-SystemSlim.ps1`** (v46): Reserved Storage off, UI ridondanti nascoste,
  DriverStore doppi vecchi rimossi, cache LCU/WinSxS/log/WER/dump, ResetBase periodico.
- **[reale]** **Updater firmato Ed25519** dei componenti CachyWin (`components.json`,
  `update-components.json`), task `CachyWin-UpdateCheck`, apply/rollback/repair, dry-run.
- **[reale]** Policy LGPO (`cachywin_lgpo.txt`), WU bloccato alla 24H2 (`TargetReleaseVersion`),
  driver da Windows Update (v47).

## 11. Backup, sicurezza, note

- **[reale]** Backup a due livelli (`docs/BACKUP.md`): Veeam Agent Free (immagine + recovery bare-metal),
  Backrest/restic on-demand; **non inclusi nella ISO** (installati on-demand).
- **[reale]** Sicurezza: motore firewall Windows (`MpsSvc`/`BFE`) + pagina Orbit (`INetFwPolicy2`);
  **Microsoft Defender assente**, nessun AV di terze parti residente.
- **[reale]** **Obsidian** per le note (installato non configurato); guida NAS come fonte primaria
  (`docs/DEV_NAS.md`, `docs/NOTES.md`); nessuna sincronizzazione preconfigurata.

## 12. Architettura (x64), portabilita'

- **[reale]** Tutto il software CachyWin residente e' **Rust/nativo** (Smooth, cachywin-shell, GlazeWM,
  rust-search; Orbit/Argus/RustyFiles/WezTerm/Zed/Oculante/DigUp/WinRust/Starship/Heronite a richiesta).
- **[reale]** **ISO universale x64**: nessun IP/share/NAS cablato; funziona su PC reali e VM.
- **[da v47]** **ARM64**: oggi CachyWin e' **solo x64**. Studio di fattibilita' in `docs/ARM64.md`.
