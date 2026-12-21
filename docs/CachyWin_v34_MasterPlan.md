# CachyWin `v34` — Master Plan, Valutazione Tecnica & Tracciamento Avanzamento

Piano esecutivo per **`_v34.iso`** (Windows 11 IoT Enterprise LTSC 2024): valutazione puntuale di ogni ottimizzazione proposta, integrazione adattiva in base all'hardware, sostituzione delle app native superflue con suite Rust gratuita offline e creazione del centro di controllo e verifica nativo **Rust + GPUI** (`cachywin-control.exe`).

**Vincoli permanenti**:
- `WinSxS`, Windows Update, `Hyper-V` (`HvHost`, `vmms`, `vmcompute`, `HNS`), `WSL 2` e driver LAN/Wi-Fi/VirtIO restano al 100% integri.
- Stampante (`Spooler`), Bluetooth (`bthserv`), SMB (`LanmanServer`), Hypervisor e profilo Energia restano **funzionali** (su `Manual` trigger-start / `0 MB` in idle o controllabili con 1 click dalla GUI GPUI).
- Zero residui, zero popup, installazione 100% offline e attivazione automatica offline (`LicenseStatus=1`).

---

## 1. Matrice di Valutazione Completa delle Ottimizzazioni Proposte

| # | Intervento Proposto | Decisione | Motivazione Tecnica / Implementazione in `v34` | Stato |
| --- | --- | --- | --- | --- |
| 1 | Per-User Services (`CDPUserSvc`, `WpnUserService`, `OneSyncSvc`, `PimIndexMaintenanceSvc`, `UnistoreSvc`, `UserDataSvc`, `BcastDVRUserService`, `MessagingService`, `CaptureService`) | `APPLY_OFFLINE` | Hive offline `SYSTEM`: `Start=4`, `UserServiceFlags=0`. Impedisce la creazione di istanze `_xxxx` per sessione (`cbdhsvc` lasciato per cronologia appunti). | [x] |
| 2 | Blocco task background UWP (`LetAppsRunInBackground = 2`) | `APPLY_OFFLINE` | Hive offline `SOFTWARE\Policies` + persistenza `LGPO.exe`. | [x] |
| 3 | Edge WebView2 vs `EdgeUpdate` / Chromium background | `KEEP_SAFE_REASON` + Policy | **`DigUp.exe` importa `WebView2`** (verificato). Tenere `EdgeWebView2` on-demand (`0` processi in idle) ed escludere solo `EdgeUpdate` + `BackgroundModeEnabled=0` / `HighEfficiencyModeEnabled=1`. | [x] |
| 4 | Minifilter Kernel (`CldFlt`, `storqosflt`, `wcifs`, `luafv`) | `APPLY_OFFLINE` (chirurgico) | `CldFlt=4`, `storqosflt=4`, `wcifs=3` (Manual: 0 overhead senza container Windows nativi; Docker WSL2 non lo usa). `luafv=2` mantenuto per compatibilità App/UAC. | [x] |
| 5 | Driver Kernel `Ndu`, `GpuEnergyDrv`, hardware legacy | `APPLY_OFFLINE` (chirurgico) | `Ndu=4`, `GpuEnergyDrv=4`, `fdc=4`, `flpydisk=4`, `parport=4`, `scfilter=4`. Mantenere `serial`/`serenum` su `Manual (3)` per serial console/QEMU. | [x] |
| 6 | Memory Manager: `DisablePagingExecutive`, `LargeSystemCache`, `PoolUsageMaximum`, `IoPageLockLimit`, `CrashDumpEnabled` | `APPLY_ADAPTIVE` + `APPLY_OFFLINE` | Offline/fisso: `LargeSystemCache=0`, `PoolUsageMaximum=60`, `CrashDumpEnabled=0`, `WerSvc=4`. Adattivo: `DisablePagingExecutive=1` solo se RAM >= 12 GB; `IoPageLockLimit` (`512MB` >=16GB / `1GB` >=32GB). | [x] |
| 7 | Shell & Font CJK (~245 MB) + Capability duplicate (`Notepad`, `ScreenClipping`) | `APPLY_OFFLINE` | Rimossi offline 17 font CJK pesanti (`mingliub`, `simsun*`, `msjh*`, `msyh*`, `YuGoth*`, `malgun*`, `msgothic`) + voci registro Fonts. Rimossa Capability `Notepad` (sostituito da `Zed`). Mantenuti `SnippingTool` (unico tool screenshot dopo eliminazione `ScreenClippingHost`), `MSPaint`, tutti i font `Segoe*`/`Consolas`/`Arial`/emoji. | [x] |
| 8 | Network Binding Trim (`ms_lltdio`, `ms_rspndr`, `ms_pacer`), `RSC OFF`, `RSS ON`, USB/NIC Power Off | `APPLY_ADAPTIVE` + `GPUI_TOGGLE` | Disabilitati al primo boot in `Tune-NetworkHardware.ps1`. `ms_server` e `ms_tcpip6` lasciati attivi ma commutabili in 1 click dalla GUI GPUI. | [x] |
| 9 | Pulizia Scheduled Tasks superflui & Pre-compilazione `.NET NGEN` | `APPLY_OFFLINE` / `PostBoot` | Disattivati ~50 task CEIP/Diag/WER/Feedback. `ngen.exe executequeueditems` (x64+x86) in `V36-PostBootFinalize` con chiamata sincrona + passata di conferma (`confirm rc=0 :: All compilation targets are up to date`). | [x] |
| 10 | CPU `IDLESTATEMAX=1`, `PERFEPP=0`, `powercfg /powerthrottling disable` dev tools, Boot quiet/timeout 0 | `APPLY_ADAPTIVE` | Applicato su profilo AC Ultimate; su batteria (DC) `CachyWin-Optimizer` torna a Bilanciato/default. `bootux disabled`, `quietboot yes`, `timeout 0`, no `useplatformclock`. | [x] |
| 11 | Storage: `SysMain` adattivo SSD/HDD, `EnablePrefetcher`, `stornvme IoQueueDepth=256`, `disableencryption=1`, TRIM check | `APPLY_ADAPTIVE` | SSD/NVMe/VirtIO -> `SysMain=4`, `EnablePrefetcher=0`; HDD -> `SysMain=2`, `EnablePrefetcher=2`. `IoQueueDepth=256`, `MaxTransferSize=1MB`, `disableencryption=1`, `memoryusage=2`. Write-cache flushing NON disabilitato (rischio corruzione NTFS senza UPS). | [x] |
| 12 | TCP `BBR2`, `loopbackfastpath=enabled`, porte dinamiche `10000..65535`, `TcpTimedWaitDelay=30`, `AFD FastSend/Recv=65536`, `EnableMulticast=0`, `NetbiosOptions=2` | `APPLY_OFFLINE` + `PostBoot` | Applicati e verificati in `V34-PostBootFinalize` + hive offline. | [x] |
| 13 | GPU `TdrDelay=10`, `TdrDdiDelay=10`, Windowed Flip Model, Mouse 1:1, Audio Ducking Off, `audiodg`/`csrss` priority, CFG selettivo su compilatori | `APPLY_OFFLINE` + `PostBoot` | Applicati in `OFF_DEF`/`OFF_SYS`/`OFF_SW`. `Set-ProcessMitigation -Disable CFG` su `rustc`, `cargo`, `cl`, `clang`, `lld-link`, `node`, `python`, `uv`, `sccache`, `biome`. NVIDIA per-app power + ReBAR nel `.nip` invece di global P0. | [x] |
| 14 | IFEO `SegmentHeap` (`0x08`) per app Win32/Dev + `Taskmgr -> Argus` | `APPLY_OFFLINE` + `GPUI_TOGGLE` | `FrontEndHeapDebugOptions=0x08` su `Zed`, `wezterm-gui`, `rustyfiles`, `argus`, `DigUp`, `chrome`, `cachywin-control`. `Taskmgr.exe -> Debugger=Argus` reversibile da GUI GPUI. | [x] |
| 15 | SmartTrim & EcoQoS dinamici + LGPO persistenza (`Registry.pol`) | `APPLY_OFFLINE` + `CachyWin-Optimizer` | Integrati in `CachyWin-Optimizer.exe` (letti live da `config.json`) + `LGPO.exe /t cachywin_lgpo.txt`. | [x] |
| 16 | Servizi funzionali su `Manual` (`Spooler`, `bthserv`, `LanmanServer`, `BITS`, `wuauserv`, `wcifs`) | `APPLY_OFFLINE` + `GPUI_TOGGLE` | v36 final: `UsoSvc=Manual`, `Spooler=Automatic (Delayed Start)`, gli altri Manual; 0 MB in idle, attivabili via GPUI (`cachywin-control.exe`). | [x] |
| 17 | Hypervisor on-demand (`Ring -1` vs Bare-Metal) & Docker/Podman nativo in WSL 2 (`npiperelay`) + Dev Drive ReFS | `GPUI_TOGGLE` + `Desktop\Dev` | `hypervisorlaunchtype` resta `Auto` (WSL2/Docker pronti), commutabile `Auto <-> Off` con 1 click in GPUI. v36 final: payload offline in `Installers\WSL\` (wsl.msi, Ubuntu rootfs, Docker Engine statico, hello-world), distro `CachyWin-Ubuntu` importata offline, `Setup-WSL2-Docker.sh` offline-first + `npiperelay.exe`. | [x] |
| 18 | Offline Rust Dev Pack (`uv`, `uvx`, `sccache`, `eza`, `biome`, `rg`, `fd`, `bat`, `npiperelay`) + `%PATH%` pulito | `APPLY_OFFLINE` | Installati in `C:\Program Files\CachyWin\bin` + `PATH` compatto/pulito + `sccache`/Cargo snippet in `Desktop\Dev`. | [x] |
| 19 | Rimozione collegamenti Desktop duplicati + Associazioni file `Zed` / `Oculante` / `WezTerm` | `APPLY_OFFLINE` | Unico collegamento per app su Desktop (`Argus`, `RustyFiles`, `DigUp`, `WezTerm`, `Zed`, `Everything`, `Helium`, `CachyWin Control`, `Dev`). | [x] |
| 20 | Centro di Controllo & Verificatore nativo **Rust + GPUI** (`cachywin-control.exe`) | `APPLY_OFFLINE` | GUI nativa D3D11 + CLI `--verify --json` per audit ottimizzazioni/residui e toggle grafici senza script PowerShell manuali. | [x] |
| 21 | ReBAR, XMP/EXPO, `tREFI/tRFC` 1:1, iGPU UMA 64MB/Off, M.2 slot CPU, USB porte CPU, HPET Off, VT-x/IOMMU | `UEFI_ONLY` | Non scrivibili da OS/ISO; documentati e controllati nella tab **Hardware & UEFI BIOS** di `cachywin-control.exe` e in `Check-Hardware-UEFI.ps1`. | [x] |

---

## 2. Avanzamento Fasi Build & Verifica `v34`
- [x] **Step 1**: Creazione Master Plan e pulizia `_v30*` su Proxmox (`41 GB` liberi in `rpool/var-lib-vz`)
- [x] **Step 2**: Download Rust Dev Pack (`uv`, `sccache`, `eza`, `biome`), `npiperelay.exe` e `LGPO.exe` (verificati `PE32`/`PE32+`)
- [x] **Step 3**: Compilazione e verifica visiva `cachywin-control.exe` (`3,5 MB`, Rust + GPUI 0.2.2) su VM `9002` (CLI `--verify` + GUI D3D11 verificata)
- [x] **Step 4**: Chirurgia offline WIM (`install_v34.wim`: Notepad `rc=0` + 16 font CJK `244,8 MB` + hive offline compattati + LZX split `3767 MiB` `install.swm`)
- [x] **Step 5**: Upgrade `CachyWin-Optimizer.exe`, `V34-AutoSetup.ps1`, `V34-PostBootFinalize.ps1`, `LGPO`, script WSL2 Docker, `build_v34.sh` → `_v34.iso` (`12.350.527.488` byte, `XOK`) & `_v34_usb8g.img` (`6.442.450.944` byte)
- [x] **Step 6**: Installazione pulita 100% offline su VM `9002` (convergenza a `2409 s`, `LIC=1`), `cachywin-control.exe --verify` come `DevUser`: **PASS=31 WARN=1 FAIL=0**, idle `1267 MB` RAM / `0,86%` CPU / `60` processi / `62` servizi

### Punti aperti dopo v34
- `WARN` Loopback Fast-Path: il comando `netsh int tcp set global loopbackfastpath=enabled` è nello script, ma `netsh int tcp show global` su questa build non mostra nessuna riga "Loopback", quindi lo stato non è verificabile così (BBR2 invece è verificato come attivo).
- `ngen.exe executequeueditems` ha restituito `rc=-1` (x64 e x86): la precompilazione .NET non è confermata.
- `Set-Acl` su `AutoLogger\NetCore` è ancora negato (protezione del kernel); `ACTIVE_AUTOLOGGERS_COUNT=7`.
- L'icona `Revision Tool` (installata da ReviOS) è ancora sul Desktop.
- La GUI GPUI è stata verificata a schermo durante la build (Step 3); sull'ISO installata l'avvio da QGA non è stato confermato (`GUI_LAUNCHED=False`, task schedulato da sessione SYSTEM).

---

## 3. `v35` — Chiusura dei punti aperti (2026-12-18)
Base `_v34.iso` (stesso `install.swm`), cambiano solo script di primo avvio e verificatore. Build: `/root/v35_assets/build_v35.sh` su Proxmox.

| Punto aperto `v34` | Causa reale trovata | Correzione `v35` | Esito verificato |
| --- | --- | --- | --- |
| `WARN` Loopback Fast-Path | `loopbackfastpath` non esiste più in `netsh` su LTSC 2024: l'**intero** comando combinato falliva, quindi anche RSC off e timestamps off non venivano applicati | Un `netsh` per parametro con esito nel log; Loopback rimosso; `initialRto` lasciato a 1000 ms. Verificatore: controllo sostituito da "TCP BBR2 & Segment Coalescing" | RSC `disabled`, timestamps `disabled`, BBR2 attivo; `PASS` |
| NGEN `rc=-1` | La coda viene compilata tutta; `0x80070002` arriva solo alla fine (servizio .NET di ottimizzazione rimosso) | Chiamata sincrona + secondo passaggio di conferma nel log | `confirm rc=0 :: All compilation targets are up to date` (x64 e x86) |
| `NetCore` non scrivibile | Chiave di proprietà di `TrustedInstaller` | `Lock-AutoLogger.ps1`: SeTakeOwnership/SeRestore, owner Administrators, `Start=0` | `NetCore Start=0` anche dopo riavvio, sessione non più attiva; AutoLogger attivi `7 → 6` |
| Icona `Revision Tool` | Creata dall'installer ReviOS sul Desktop pubblico | Rimossa in `V35-PostBootFinalize` (resta nel menu Start) | Desktop pubblico vuoto |
| GUI non confermata | Il test via QGA girava come SYSTEM, non nella sessione utente | Nessuna modifica all'app; test con task interattivo di DevUser | Finestra "CachyWin Control Center v35" aperta, audit completo |

- [x] Build `_v35.iso` (`12.350.535.680` byte, `XOK`, entrambi i livelli verificati) e `_v35_usb8g.img`
- [x] Installazione pulita 100% offline su VM `9002` (convergenza `2419 s`) + riavvio: **PASS=32 WARN=0 FAIL=0**, idle `1095 MB` RAM / `0,59%` CPU / `62` processi / `65` servizi

### Rimasto aperto dopo `v35`
- Windows rimette `ReadyBoot` a `Start=1` a ogni avvio; la sessione non è attiva a desktop (nessun costo in idle).
- `cachywin-control.exe` v35 è una patch binaria a parità di lunghezza delle stringhe dell'eseguibile v34: i sorgenti sono allineati, ma serve di nuovo una toolchain MSVC + GPUI per ricompilarlo.
- - Changelog ISO: aggiornato in v36 final (sezione v36 final); checkbox di questa matrice spuntate secondo `audit/requirements-audit.md`.
---

## 4. `v36` - Manutenzione, Self-Healing, GPUI v36 e chiusura audit (2026-12-18/19)
- v36: manutenzione settimanale `CachyWin-Maintenance`, self-heal su eventi WU 19/43 `CachyWin-SelfHeal-WU`,
  policy WU/EdgeUpdate/SystemRestore/WPBT/DeviceMetadata, drift audit vs golden snapshot, card GPUI
  "Manutenzione Zero-Touch & Self-Healing" e 36 check `--verify`; repo Git + release pipeline + golden pipeline.
- v36 final (chiusura dei 11 punti audit): GUID NVIDIA `11ce` + NVIDIA Profile Inspector con import `.nip`;
  `set_power_mode` GPUI con `ultimatePlanGuid`/`balancedPlanGuid` da `config.json` e `cachywin-control.exe`
  ricompilato da sorgente; `UsoSvc` Manual; Spooler Automatic (Delayed Start); WSL2/Docker offline;
  profilo Default (`.wslconfig`, `.wezterm.lua`, `.gitconfig`, `.cargo\config.toml`, menu WezTerm);
  `PrintScreenKeyForSnippingEnabled=1`; cargo config con `sccache`; `DoHPolicy=1`; changelog ISO e questa
  matrice aggiornati; verificatore a 41 check. Lista completa modifiche vs ISO base: `docs/CHANGES_VS_BASE_ISO.md`.
