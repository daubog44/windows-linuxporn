# CachyWin — Lista completa delle modifiche rispetto alla ISO Windows 11 IoT Enterprise LTSC 2024 standard

Base di partenza: `en-us_windows_11_iot_enterprise_ltsc_2024_x64_dvd_f6b14814.iso` (build `26100.1742`),
poi base debloated MicroWin / ReviOS 26.10 CLI, poi tutte le modifiche CachyWin `v12 → v36` (v36 final).
Riepilogo per categoria: `docs/BASELINE_VS_STANDARD.md`. Audit richieste/evidenze: `audit/requirements-audit.md`.
Dettaglio cronologico per versione: `CHANGELOG.md`.

> Legenda: **[offline]** = applicato offline (WIM/hive/immagine), **[postboot]** = `V36-PostBootFinalize.ps1`
> (SYSTEM, primo avvio dopo il setup), **[setup]** = `V36-AutoSetup.ps1` (primo logon), **[runtime]** =
> servizio/task/GPUI a sistema installato, **[v36f]** = aggiunto nella chiusura audit v36.

---

## 1. ISO, installazione, primo avvio

- **[offline] ISO ibrida UEFI + BIOS**: `xorriso` con `etfsboot.com`, `efisys_noprompt.bin` (zero prompt),
  `-isohybrid-mbr`, GRUB UEFI come chainloader; seconda partizione GPT FAT32 `USBEFI` appesa e sincronizzata
  con `_usb8g.img`; `install.wim` splittato in `sources/install*.swm` (≈ 3.8 GiB) per compatibilità FAT32.
- **[offline] Unattend generato a runtime** (`sources\oem\prep.cmd` + `tpl_*.part`): partizionamento GPT
  automatico, account locale `DevUser` (amministratore, password lab documentata `DevWin11!2026`),
  autologon, nessun OOBE/account Microsoft/BitLocker, zero clic.
- **[offline/setup] OpenSSH Server** installato e attivo sulla porta 22, accesso password abilitato.
- **[offline] Driver VirtIO/NetKVM** in `Drivers_Extra` e nell'immagine (in boot.wim solo netkvm, vioscsi, vioser, viostor) + pacchetti
  LAN/Wi-Fi/Bluetooth, vedi `docs/DRIVERS.md`; `virtio-win-guest-tools` disabilitato in FirstLogon; QEMU Guest Agent installato solo su VM QEMU/KVM.
- **[offline] Attivazione automatica integrata** (`sources/oem/oem.ps1` + helper `sources/oem/pkg/oem-provision.exe` in un unico file):
  attivazione al primo logon, retry via `OemActivatePostReboot`, esito `LicenseStatus=1`.
- **[setup] Script payload** in `C:\Program Files\CachyWin\`: `V36-AutoSetup.ps1`, `V36-PostBootFinalize.ps1`,
  `CachyWin-Maintenance.ps1`, `CachyWin-SelfHeal.ps1`, `CachyWin-Optimizer.cs`, `Lock-AutoLogger.ps1`,
  `Tune-NetworkHardware.ps1`, `Tune-NvidiaGpu.ps1`, `Enable-IrqTuning.ps1`, `Enable-MsiMode.ps1`,
  `Toggle-MPO.ps1`, `Toggle-Printer.ps1`, `Check-Hardware-UEFI.ps1`, `Setup-WSL2-Docker.sh`, `cachywin_lgpo.txt`,
  `tools\LGPO.exe`, `bin\*` (Rust CLI + NVIDIA Profile Inspector **[v36f]**), `cachywin-control.exe`.
- **[setup] Pulizia automatica** di `C:\ReviOS`, `C:\Installers`, `C:\Drivers_Extra`, `C:\Licenses`, `C:\Dev`,
  `C:\wimwork`, `C:\build_gpui`, `C:\prep.log`, `C:\Windows\Temp\pkg`, lettere fantasma `D:`/`F:`/RAW 0B.

## 2. Debloat, app rimosse e sostituzioni

- **[offline] Rimossi**: Microsoft Edge (+ task/updater; WebView2 tenuto perché richiesto da DigUp), OneDrive,
  Teams, Xbox, YourPhone, DevHome, Photos; **Microsoft Defender** (servizi `Wd*`/`Sense`/`MsSec=4`,
  definizioni rimosse, `MpCmdRun` assente); Windows Media Player legacy, Internet Explorer, VBSCRIPT,
  PowerShell ISE, OCR/Speech/TTS/Handwriting, OneSync, Print Management Console, Wallpapers extended.
- **[offline] Notepad rimosso** (sostituito da Zed) + capability `Notepad`; **17 font CJK** pesanti rimossi
  (~245 MB, voci registro `Fonts` pulite; Segoe/Consolas/emoji/Arial tenuti).
- **[offline] 12 capability DISM** rimosse (Sense.Client, IE, Hello.Face, OneSync, Speech/OCR, WMP, ISE,
  VBSCRIPT, Print.Management.Console, StepsRecorder, MathRecognizer), componenti AI WinSxS, ~50 task
  pianificati rumorosi (CEIP/Diag/WER/Feedback/CloudExperienceHost/Chkdsk/Maintenance…), task EdgeUpdate.
- **[offline] SearchHost.exe** rinominato (`SearchHost.exe.disabled`), 0 processi; indicizzazione → **DigUp**
  + **Everything** (servizio).
- **[offline/setup] Sostituzioni**: **Argus** al posto di Task Manager (IFEO `Debugger` reversibile da GPUI);
  **RustyFiles** file manager (portable + collegamento); **WezTerm** terminale (config GPU, menu contestuale
  Explorer); **Zed** IDE/editor predefinito per `.txt .md .json .toml .yml .yaml .log .ini .ps1 .rs .py .js .ts .sh`;
  **Oculante** visualizzatore immagini (`.png .jpg .jpeg .bmp .gif .avif .ico .tiff`); **Helium** browser
  predefinito; **Snipping Tool** unico strumento screenshot (`PrintScreenKeyForSnippingEnabled=1`,
  `ScreenClippingHost` eliminato) **[v36f]**.
- **[offline] Rust CLI Power Pack** in `C:\Program Files\CachyWin\bin` + primo in `PATH` (PATH compatto e
  ordinato): `uv`, `uvx`, `sccache`, `rg`, `fd`, `bat`, `eza`, `biome`, `npiperelay`; `nvidiaProfileInspector.exe`
  **[v36f]**. `LGPO.exe` in `tools\`.
- **[offline] Altro software offline**: Git, Node.js, Python 3.14, 7-Zip, RustyFiles, WezTerm, Zed, DigUp,
  Everything, Argus, Oculante, Helium.

## 3. Servizi, driver, kernel, ETW

- **[postboot] Servizi funzionali su Manual** (partono on-demand): `bthserv`, `LanmanServer`, `BITS`,
  `wuauserv`, `UsoSvc` **[v36f]**, `smphost`, `nvagent`, `wcifs`. **Spooler** su **Automatic (Delayed Start)**
  **[v36f]** (prima Manual senza trigger). Hyper-V/WSL (`HvHost`, `vmms`, `vmcompute`, `HNS`) attivi.
- **[postboot] Disabilitati**: `DPS`, `WdiServiceHost`, `WdiSystemHost`, `WpnService`, `CDPSvc`, `WSearch`,
  `lmhosts`, `DiagTrack`, `dmwappushservice`, `DoSvc`, `WerSvc`; `SysMain` disabilitato su SSD/NVMe/VirtIO
  (auto su HDD); `SearchHost` rinominato.
- **[offline/postboot] Per-User Services** `Start=4` (`UserServiceFlags=0`): `CDPUserSvc`, `WpnUserService`,
  `OneSyncSvc`, `PimIndexMaintenanceSvc`, `UnistoreSvc`, `UserDataSvc`, `BcastDVRUserService`,
  `MessagingService`, `CaptureService` (+ istanze `_*`).
- **[offline] Driver/minifilter**: `CldFlt=4`, `storqosflt=4`, `Ndu=4`, `wcifs=3` (Manual), `GpuEnergyDrv=4`,
  `fdc=4`, `flpydisk=4`, `parport=4`, `scfilter=4`; `luafv=2` tenuto; `serial`/`serenum` Manual.
- **[postboot] ETW AutoLogger**: 15 logger rumorosi spenti (`Start=0`), `NetCore`, `ReadyBoot`,
  `SpoolerLogger` protetti con owner Administrators + ACL (`Lock-AutoLogger.ps1`, Write/SeTakeOwnership);
  AutoLogger attivi a idle ≤ 8.
- **[offline/postboot] Kernel/Memoria**: `Win32PrioritySeparation=38`, `GlobalTimerResolutionRequests=1`,
  `ThreadDpcEnable=1`, `DistributeTimers=1`, `IRQ8Priority=1`, `PowerThrottlingOff=1`,
  `tscsyncpolicy enhanced`, `disabledynamictick yes`, `hypervisorlaunchtype auto`, `vsmlaunchtype off`,
  `loadoptions DISABLE-VBS,DISABLE-LSA-ISO`; `SvcHostSplitThresholdInKB=0x04000000` (64 GB) → `svchost` ~24;
  `LargeSystemCache=0`, `PoolUsageMaximum=60`, `CrashDumpEnabled=0`, `DisablePagingExecutive=1` solo se
  RAM ≥ 12 GB, `IoPageLockLimit` 512 MB (≥16 GB) / 1 GB (≥32 GB); `MMAgent`: MemoryCompression ON,
  PageCombining ON, ApplicationLaunchPrefetching/PreLaunch/OperationAPI OFF; `SeLockMemoryPrivilege`;
  VBS/HVCI/Secure System off (`HyperVVirtualizationBasedSecurityOptout=1`, `LsaCfgFlags=0`, `Enabled=0`).
- **[offline/postboot] Energia**: piano AC **Ultimate Performance** duplicato con set completo
  (`IDLESTATEMAX=1`, `PERFEPP=0`, `PROCTHROTTLEMIN=5`, NVMe timeout 0, HeteroPolicy),
  `CachyWin-Optimizer.exe` (.NET nativo): AC→Ultimate + timer 0.5 ms + SmartTrim + EcoQoS, DC→Bilanciato;
  `config.json` con `ultimatePlanGuid`/`balancedPlanGuid`; Fast Startup/ibernazione off (`powercfg /h off`);
  `bootux disabled`, `quietboot`, `timeout 0`; disabilitazione PowerThrottling e CFG selettivo su
  compiler/dev tool; `IFEO csrss` IoPriority, `audiodg` CPU High, Segment Heap su app Win32/dev.
- **[offline/postboot] Storage**: `SysMain` adattivo SSD/HDD, `EnablePrefetcher` adattivo, `stornvme`
  `IoQueueDepth=256`, `MaxTransferSize=1 MiB`, NVMe `IdlePowerMode=0`/timeout 0/NOPPME=0, `disableencryption=1`,
  `disablelastaccess=1`, `disable8dot3=1`, `memoryusage=2`, TRIM on, pagefile fisso 4096 MB,
  `CompactOS XPRESS4K`, DISM `/StartComponentCleanup /ResetBase` **[postboot]**, hive compattati **[offline]**.
- **[offline/postboot] Rete**: TCP `BBR2`, RSC off, RSS on, timestamps off, heuristics off, porte dinamiche
  `10000-65535`, `TcpTimedWaitDelay=30`, AFD `FastSendDatagramThreshold`/`FastCopyReceiveThreshold=65536`,
  `MaxNegativeCacheTtl=0`, LLMNR off + NetBIOS off, unbind `ms_lltdio`/`ms_rspndr`/`ms_pacer`,
  Delivery Optimization locale (`DODownloadMode=0`), risparmio energia NIC/USB off, Nagle off,
  control-flow/EEE/Green Ethernet/power-saving/interrupt moderation off su NIC fisiche (`Tune-NetworkHardware.ps1`),
  DoH consentito non obbligatorio (`DoHPolicy=1`) **[v36f]**, IPv6 commutabile da GPUI.
- **[offline/postboot] GPU/Input/Audio**: `TdrDelay=10`, `TdrDdiDelay=10`, HAGS (`HwSchMode=2`), MSI Mode +
  IRQ affinity fuori dal Core 0, MPO toggle, NVIDIA tweaks con GUID classe corretto `11ce` **[v36f]** +
  import `.nip` con NVIDIA Profile Inspector solo se GPU NVIDIA presente **[v36f]**, Windowed Flip Model,
  mouse 1:1 (`MouseSpeed=0`), audio ducking off, `audiodg` High, DWM trasparenze/animazioni off,
  ClearType e anteprime on, `SystemResponsiveness=10`, `NetworkThrottlingIndex`, profilo Games.
- **[offline/setup] Shell/Explorer**: desktop pulito (niente duplicati/collegamenti extra), `Desktop\Dev`
  con `.wslconfig` e `wsl.conf.template`; associazioni file Zed/Oculante; Explorer mostra estensioni e file
  nascosti; icona Revision Tool rimossa dal Desktop.

## 4. Policy (LGPO + registro)

- `LetAppsRunInBackground=2`, SmartScreen off, `DODownloadMode=0`, `EnableMulticast=0`, `AllowTelemetry=0`,
  `AllowGameDVR=0`, Chrome/Chromium `BackgroundModeEnabled=0` + `HighEfficiencyModeEnabled=1`.
- Windows Update: `ExcludeWUDriversInQualityUpdates=1` (+ alias singolare), `TargetReleaseVersion=1`,
  `ProductVersion="Windows 11"`, `TargetReleaseVersionInfo="24H2"`, `UpdateNotificationLevel=2`,
  `AU\NoAutoUpdate=0`; rimosso `DisableWindowsUpdateAccess`.
- EdgeUpdate lock: `DoNotUpdateToEdgeWithChromium=1`, `InstallDefault=0`, `UpdateDefault=0`.
- `DisableSR=1` + `vssadmin delete shadows /all /quiet`; servizi `edgeupdate`/`edgeupdatem` disabilitati, task `MicrosoftEdgeUpdate*` rimossi e cartella client `EdgeUpdate` eliminata (evita che si auto-reinstalli); `DisableWpbtExecution=1`;
  `PreventDeviceMetadataFromNetwork=1`; `SearchOrderConfig=0`; `DoHPolicy=1` **[v36f]**;
  `MaximumTunnelEntries=0`; `mftzone 2`; event log System/Application cap 8 MB.
- Tutte le policy in `C:\Program Files\CachyWin\cachywin_lgpo.txt` (riapplicate da manutenzione e self-heal);
  lista registry dirette in `CachyWin-SelfHeal.ps1` (16 voci con DoH **[v36f]**).

## 5. Dev / WSL2 / Docker (offline)

- **[offline] Funzionalità Windows** abilitate in immagine: Hyper-V, WSL, VirtualMachinePlatform,
  HypervisorPlatform, Containers.
- **[v36f] Payload offline in `Installers\WSL\`**: `wsl.msi` (WSL 3.0.5 x64), `rootfs.tar.gz` (Ubuntu base
  24.04.5), `docker.tgz` (Docker Engine statico 29.10.2: `dockerd`, `docker`, `containerd`, `runc`, `ctr`, …),
  `hello-world.tar` (rootfs con il binario `hello`), `setup-in-distro.sh`; copiati in `C:\ProgramData\CachyWin\WSL\`.
- **[setup] Distro WSL2 `CachyWin-Ubuntu`** importata offline con `wsl --import`, Docker Engine statico
  estratto in `/usr/local/bin`, daemon avviato da `/etc/profile.d/cachywin-docker.sh`
  (`--iptables=false --ip6tables=false`), immagine `hello-world` caricata, utente `cachy` con sudo.
- **[setup] `Setup-WSL2-Docker.sh`** (anche in `Desktop\Dev`): usa il bundle offline se presente, fallback
  `apt` online solo se assente; `npiperelay.exe` in `bin\` per esporre il socket senza Docker Desktop.
- **[setup] `.wslconfig`** dinamico (50% RAM, swap 2 GB, `networkingMode=mirrored`, `dnsTunneling`,
  `autoProxy`, `autoMemoryReclaim=gradual`, `sparseVhd=true`, `guiApplications`).
- **[v36f] Profilo Default** (`C:\Users\Default`): `.wslconfig`, `.wezterm.lua`, `.gitconfig` (`longpaths`,
  `autocrlf=input`, `defaultBranch=main`), `.cargo\config.toml` (`rustc-wrapper = "sccache"`), menu
  contestuale WezTerm e `PrintScreenKeyForSnippingEnabled=1` nell'hive NTUSER.DAT di Default.
- **[v36f] Cargo veloce**: `%USERPROFILE%\.cargo\config.toml` con `rustc-wrapper = "sccache"` per DevUser
  e per il profilo Default; `sccache.exe` in `bin\` (già nel PATH). `lld-link` solo se LLVM incluso.

## 6. Manutenzione zero-touch, self-healing, drift audit (v36)

- **`CachyWin-Maintenance`** (domenica 03:30, SYSTEM, `StartWhenAvailable`, `IgnoreNew`, limite 2 h):
  DISM `StartComponentCleanup`, pulizia `SoftwareDistribution\Download`, Temp, archivi CBS > 14 gg,
  `Optimize-Volume -ReTrim` su C:, cap log 8 MB, riapplica LGPO, **drift audit** contro
  `C:\ProgramData\CachyWin\golden-state.json` (servizi running, task non-Microsoft, driver kernel,
  minifilter); scrive `maintenance-last.json`, `maintenance-history.log`, `CachyWin-Maintenance.log`.
- **`CachyWin-SelfHeal-WU`** (evento System `WindowsUpdateClient` ID 19/43, SYSTEM): riapplica 16 policy
  registry + LGPO, ripristina `Start` dei servizi di tuning (`UsoSvc=3`, `Spooler=2 + DelayedAutostart`,
  `bthserv=3`, `LanmanServer=3`, driver bloccati) **[v36f]**, ri-blocca AutoLogger; scrive
  `selfheal-last.json` e `CachyWin-SelfHeal.log`.
- **Golden snapshot** creato da `V36-PostBootFinalize.ps1` (servizi, task, driver, minifilter) e
  `maintenance-last.json` inizializzato.

## 7. CachyWin Control Center (Rust + GPUI 0.2.2)

- `cachywin-control.exe` (GUI D3D11 + CLI `--verify [--json --out f]`): Dashboard KPI, card **Manutenzione
  Zero-Touch & Self-Healing (v36)** con ultimo esito, drift, prossima esecuzione, ultimo self-heal e pulsanti
  **Esegui Manutenzione Ora** / **Esegui Self-Heal Ora**; toggle grafici: Spooler, Bluetooth, SMB,
  Hypervisor (Auto/Off), profilo Energia (GUID letto da `config.json` **[v36f]**), SmartTrim, EcoQoS,
  Argus/Taskmgr, MPO, Trasparenze, IPv6, Push, pulizia residui, RustyFiles.
- `--verify`: **41 check** (v36 final) — include 4 check v36 Manutenzione/Self-Healing + `UsoSvc` Manual,
  Spooler Auto (Delayed), `PrintScreenKeyForSnippingEnabled=1`, `~/.cargo/config.toml` con sccache,
  profilo Default ereditato, `DoHPolicy=1` **[v36f]**.

## 8. Pulizia e residui

- Rimozione automatica di collegamenti duplicati (Everything/Argus/DigUp/Revision Tool), file di staging,
  popup ReviOS, cartelle temporanee; pulizia lettere fantasma `D:`/`F:`/volumi RAW 0B; verifica "0 residui".

## 9. Limiti noti / scelte deliberate

- **Non fatti di proposito**: `bam.sys` off, override `KnownDLLs`, rimozione `WinRE.wim`/pacchetti CBS,
  Chocolatey/Scoop (non presenti su LTSC), compattazione LZX choco, NVCleanstall (dipende dalla GPU),
  write-cache buffer flushing off (rischio NTFS), RAM-disk (ImDisk rimosso su richiesta).
- **Hardware/firmware**: parametri BIOS/UEFI (ReBAR, XMP/EXPO, VT-x/IOMMU, C-state, ASPM, CSM/Fast Boot)
  non scrivibili da OS/ISO → `Check-Hardware-UEFI.ps1` + tab "Hardware & UEFI BIOS" con checklist.
- **Dipendenze hardware**: audio enhancement/48 kHz/HDMI ghost, XHCI IMOD, shader cache, CRU/EDID,
  chipset driver (solo VirtIO + LAN/Wi-Fi inbox), CPU Sets, kernel BORE WSL, `lodctr /d`,
  `TextInputHost` preload (solo EcoQoS).
- **Opzionali non inclusi per spazio**: installazione automatica di `pwsh.msi`; associazione RustyFiles
  per le cartelle come toggle GPUI reversibile (non predefinita). DoH è solo policy "consentito".

---

## 10. Artefatti v36 final e verifica

Dimensioni, SHA256 e metriche e2e esatti: `releases/manifest.json`, `docs/V36_RELEASE_NOTES.md`.
Golden image: pipeline in `golden/` (stato in `docs/HANDOFF_v36.md`).
