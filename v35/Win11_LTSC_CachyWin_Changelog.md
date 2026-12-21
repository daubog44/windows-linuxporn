# Windows 11 IoT Enterprise LTSC 2024 — CachyWin Custom ISO Changelog (`v29` → `v35`)

Documentazione tecnica completa delle modifiche, degli script, delle chiavi di registro e dei benchmark verificati end-to-end in ambiente Proxmox/KVM (VM `9002`, installazione 100% offline con `link_down=1` e zero interazioni manuali).

---

## 1. Architettura della Pipeline 100% Automatica Offline

1. **ISO Ibrida Dual-Boot (BIOS + UEFI + GRUB Chainloader)**:
   - Costruita con `xorriso` (`-isohybrid-mbr`, `etfsboot.com`, `efisys_noprompt.bin`) e seconda partizione GPT FAT32 (`USBEFI`, sincronizzata byte-per-byte con `_usb8g.img`).
   - **GRUB UEFI** funge esclusivamente da chainloader per caricare i moduli NTFS su USB e avviare il bootloader Windows (`install.wim > 4 GB` / `install.swm` splittati a `3800 MB`). Nessun file GRUB viene installato sul disco fisso Windows.
2. **Automazione Setup (`unattend.xml` + `FirstLogonCommands`)**:
   - Generazione automatica `C:\Windows\Panther\unattend.xml` (`sources\oem\tpl_3.part`): partizionamento auto, utente `DevUser`, bypass OOBE/Account Microsoft/BitLocker, esecuzione automatica di:
     1. `Setup-OpenSSH.ps1` (OpenSSH Server automatico porta 22 + chiave + password `DevWin11!2026`).
     2. `sources\oem\oem.ps1` (staging del bundle e attivazione automatica: tentativo online con fallback offline).
     3. `FirstLogon.ps1` → `V30-AutoSetup.ps1` / `V33-AutoSetup.ps1` (esegue tutta la configurazione offline CachyWin, installa ReviOS CLI + software e arma i task `SYSTEM ONSTART` post-reboot).
3. **Finalizzazione Post-Reboot (`NT AUTHORITY\SYSTEM`)**:
   - `OemActivatePostReboot`: completa l'attivazione dopo il commit CBS e si auto-elimina insieme a `C:\Windows\Temp\pkg`.
   - `V33-PostBootFinalize` (ex `V32-PostBootFinalize`): esegue le operazioni che richiedono privilegi `SYSTEM` (`sc.exe` su servizi protetti, `/Online /StartComponentCleanup /ResetBase`, `secedit SeLockMemoryPrivilege`, ri-asserzione `MMAgent` / `SvcHostSplitThresholdInKB`, AutoLogger ETW + ACL ReadOnly, IRQ affinity + hardware NIC tuning post-PnP, rimozione lettere fantasma RAW `0B`, cleanup residui) e si auto-elimina.

---

## 2. Storico delle Versioni (`v29` → `v30` → `v31` → `v32` → `v33`)

### Base `v29` — Fondamenta MicroWin/ReviOS + OpenSSH + Attivazione Ibrida
- Base OS: Windows 11 IoT Enterprise LTSC 2024 (`26100.1742`), privo di Store/UWP consumer.
- OpenSSH Server (`sshd` + `ssh-agent` Automatic, Firewall port 22 Open) preconfigurato per `DevUser`.
- Attivazione automatica ibrida in `oem.ps1` (tentativo online se rete/DNS attivi, altrimenti fallback offline).
- **Limiti superati nelle versioni successive**: finestra interattiva popup post-install, residui Microsoft Defender ripristinati da Windows Update, solo driver `NetKVM` presente, Microsoft Edge installato, nessuna pre-abilitazione Hyper-V/WSL 2.

### Versione `v30` — Full Offline AME/ReviOS CLI, Zero Popup, Virtualizzazione, Helium & VirtIO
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
  - Patchato `vbs.yml` di ReviOS affinché `hypervisorlaunchtype` resti `Auto` (`HvHost` e `vmms` attivi).
- **Driver Completi Proxmox/KVM + LAN/Wi-Fi + DevTools Offline**:
  - Iniettati offline in `install.wim` e `boot.wim`: `balloon`, `fwcfg`, `netkvm`, `pvpanic`, `qxldod`, `smbus`, `viofs`, `viogpudo`, `vioinput`, `viorng`, `vioscsi`, `vioser`, `viosock`, `viostor`, `rt640x64` (Realtek LAN), `mtkwecx`/`mtkwl6ex` (MediaTek Wi-Fi 7), Qualcomm QCA61x4A/WCN685x/WCN785x, Atheros BT, più `qemu-ga-x86_64.msi` su QEMU/KVM.
  - DevTools offline: `7-Zip`, `Git 2.56.1`, `Node.js v26.15.0`, `Python 3.14.11`.

### Versione `v31` — Ispirazione CachyOS, Everything Search, VRAM RAM-Disk Dinamico, Cleanup Completo
- **Scheduler, Timer & Kernel (stile CachyOS)**:
  - `Win32PrioritySeparation = 0x26` (`38` dec: quanti brevi variabili, boost foreground elevato).
  - `GlobalTimerResolutionRequests = 1` + **`CachyWin-Optimizer.exe`** (`CachyWin-Optimizer.cs` compilato nativo con `.NET csc.exe`, **~2,5–4 MB RAM**, 0% CPU idle): forza risoluzione timer globale a **0,5 ms (`5000` × 100ns)** via `NtSetTimerResolution` e pulisce la Standby List sotto soglia via `NtSetSystemInformation(MemoryPurgeStandbyList)` (`SeProfileSingleProcessPrivilege = True`).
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
  - Se GPU >= 8 GB VRAM: alloca `R:` (`VRAM_CACHE`, 25% della VRAM, 2–8 GB, junction su `Desktop\Dev\.vram-cache`) quando l'uso VRAM è < 25% per 15s e **smonta automaticamente `R:`** se l'uso VRAM > 45% o VRAM libera < 3 GB (zero TDR/stutter; nessun `pagefile.sys` su `R:`).
- **WSL 2 Dinamico & Cleanup Totale**:
  - Cartella **`Desktop\Dev`** (al posto di `C:\Dev`) con `.wslconfig` dinamico (`memory=50% RAM`, `swap=2GB`, `networkingMode=mirrored`, `autoMemoryReclaim=gradual`, `sparseVhd=true`, `pageReporting=true`) + `wsl.conf.template`.
  - Cleanup totale di `C:\ReviOS`, `C:\Installers`, `C:\Drivers_Extra`, `C:\Licenses`, `C:\prep.log`, `C:\Windows\Temp\pkg` e rimozione lettere fantasma RAW 0B (`D:`, `F:`) via `mountvol /d`.

### Versione `v32` — Chirurgia Low-Level (Offline Hives, CompactOS, IRQ Affinity, Thread Director, ETW Trim, WinSxS ResetBase)
Tutte le aggiunte integrate in **`_v32.iso`** sia negli **Hive Offline** (`SYSTEM`, `SOFTWARE`, `Default\NTUSER.DAT` dentro `install.wim` prima ancora del primo boot) sia negli script **`V32-AutoSetup.ps1` / `V32-PostBootFinalize.ps1`**:

1. **Chirurgia Avanzata WIM Offline (`install.wim`)**:
   - Join → iniezione diretta registro negli hive offline → ottimizzazione/ricompressione `LZX` multi-thread e split via `wimlib-imagex`.
   - Tentativo `DISM /Cleanup-Image /StartComponentCleanup /ResetBase` offline + esecuzione finale **`DISM /Online /Cleanup-Image /StartComponentCleanup /ResetBase`** post-ReviOS CBS per ridurre permanentemente `WinSxS`.
2. **Storage, CompactOS & NVMe Latency (`APST = 0 ms`)**:
   - **`compact /compactos:always`** (`XPRESS4K` su binari OS: risparmia ~2–3 GB su disco e riduce la file cache in RAM).
   - `stornvme\Parameters\Device`: `IdlePowerMode = 0`, `IoLatencyCap = 0`.
   - Sblocco Power GUID `0012ee47-9041-4b5d-9b77-535fba8b1442`: `Primary NVMe Idle Timeout` (`d639518a-...`) = **`0 ms`**, `NVMe NOPPME` (`fc7372b6-...`) = **`0`**.
   - NTFS offline + live: `disablelastaccess = 1`, `disable8dot3 = 1`, `memoryusage = 2`, `encryptpagingfile = 0`.
   - Verifica stato DirectStorage / BypassIO (`fsutil bypassio state c:\`).
3. **Interrupt Affinity & Kernel Scheduling su CPU Ibride**:
   - **`Enable-IrqTuning.ps1`**: oltre a `MSISupported = 1` + `DevicePriority = 3 (High)`, calcola dinamicamente P-Core fisici dedicati **fuori dal Core 0** (`DevicePolicy = 4`, `AssignmentSetOverride` bitmask `REG_BINARY` per GPU, Storage/NVMe e NIC; USB su `DevicePolicy = 5`).
   - **`Control\Session Manager\kernel`**: `ThreadDpcEnable = 1` (Threaded DPC su più core invece di saturare Core 0), `DistributeTimers = 1`, `IRQ8Priority = 1`.
   - **Thread Director / CPU Ibride (`54533251-...`)**: sbloccati (`Attributes = 2`) e impostati su AC: `HeteroPolicy = 0`, `HeteroThreadSchedulingPolicy = 2` (*Prefer performant processors*), `HeteroShortRunningThreadSchedulingPolicy = 2` (*Prefer performant processors*).
   - `Control\Power\PowerThrottling\PowerThrottlingOff = 1`.
4. **Taglio Rumore Kernel (ETW AutoLoggers) & Pipeline Grafica**:
   - Impostato **`Start = 0`** (sia negli hive offline che post-boot) su 15 AutoLogger non essenziali (`Circular Kernel Context Logger`, `DiagLog`, `FilterMgr-Logger`, `LwtNetLog`, `Microsoft-Windows-Rdp-Graphics-RdpIdd-Trace`, `NetCore`, `NtfsLog`, `ReadyBoot`, `ReFSLog`, `WdiContextLog`, `WiFiSession`, `CimFSUnionFS-Filter`, `DefenderApiLogger`, `DefenderAuditLogger`, `CloudExperienceHostOobe`). Restano attivi solo `EventLog-System`, `EventLog-Application`, `EventLog-Security`, `UBPM`, `RadioMgr`.
   - **`Control\GraphicsDrivers`**: `HwSchMode = 2` (HAGS ON), `TdrDelay = 10`; GameDVR/AppCapture disabilitati (`AllowGameDVR = 0`, `GameDVR_Enabled = 0`, `AppCaptureEnabled = 0`).
   - **`Toggle-MPO.ps1`**: utility rapida per testare MPO (`-Mode Disable|Enable|Status`).
   - **`Tune-NvidiaGpu.ps1`**: se rileva PCI `VEN_10DE` disabilita `NvTelemetryContainer`, applica `DisableDynamicPstate = 1` / `RMHdcpKeyglobZero = 1` e genera `CachyWin-NVIDIA-Profile.nip` (Force P2 State Off, Max Pre-rendered Frames = 1, Max Performance). Su VM senza NVIDIA esce con 0 overhead.

---

## 3. Riferimenti Build & Metriche Verificate

- **`_v30.iso`**: `12.282.894.336` byte — SHA256 `c9b6f1c3b1aa137ef5f446ef562298be7aed4563d149c8287d8c4cf2faedac61`
  - VM `9002` Idle: `1453,7 MB` RAM | `76` processi | `82` servizi | `MemoryCompression=False`
- **`_v31.iso`**: `12.288.139.264` byte — SHA256 `070637c938bb9e6c381765d8d797cf12483bb15a6171411a18f5aaf9ce033aa5`
  - **`_v31_usb8g.img`**: `6.442.450.944` byte — SHA256 `77654c1a3b248a2e2e8c2190647e6e166d8434eb37fa542702de6245d7ff5bb2`
  - VM `9002` Idle: `1313,6 MB` RAM | `73` processi | `71` servizi | `MemoryCompression=True` | `0` popup | `0` residui
- **`_v32.iso`**: `12.029.558.784` byte (`11,20 GiB`) — SHA256 `824038c5dc9df8b2d2dd9b57b0a554785cd7e992a91d540949006f80fa713830`
  - **`_v32_usb8g.img`**: `6.442.450.944` byte (`6,0 GiB`) — SHA256 `107e5a681338100097201f6239d68744d78f4d4679e40b6337c7d365f60bbdc2`
  - VM `9002` Verificata 100% offline (`link_down=1`):
    - Disco `C:\` occupato: **`12,46 GB / 39,88 GB`** (`CompactOS` attivo `XPRESS4K`, `DISM /Online /StartComponentCleanup /ResetBase rc=0`)
    - AutoLogger ETW attivi (`Start=1`): scesi a **`8`** (`EventLog-Application`, `EventLog-Security`, `EventLog-System`, `NetCore`, `RadioMgr`, `ReadyBoot`, `SpoolerLogger`, `UBPM`)
    - Kernel/Scheduler: `Win32PrioritySeparation=38`, `IRQ8Priority=1`, `GlobalTimer=1`, `ThreadDpcEnable=1`, `DistributeTimers=1`, `HwSchMode=2`, `TdrDelay=10`, `PowerThrottlingOff=1`, `stornvme IdlePowerMode=0`, `IoLatencyCap=0`, `NVMe Idle Timeout=0x0`, `HeteroThreadSchedulingPolicy=2`, `HeteroShortRunningThreadSchedulingPolicy=2`
    - IRQ Tuning (`V32-IrqTuning.log`): `Red Hat VirtIO Ethernet Adapter -> MSI=1 Policy=4(Specified) Core=1 Mask=0x2` (fuori dal Core 0)
    - Optimizer & Memory: `CachyWin-Optimizer.exe` attivo (`2,81 MB` WS, `TimerReq=5000 TimerCur=5000 PurgePriv=True`), `MemoryCompression=True`, `PageCombining=True`, `PagingFiles=C:\pagefile.sys 4096 4096`, `VramRamDisk` exit `0 MB` (`max=0MB`)
    - Stato Idle: `1453,1 MB` RAM (`72–73` servizi con Hyper-V/WSL/Containers/Everything/sshd/QEMU-GA attivi, CPU `8,1%` media post-boot, `C:\` privo di residui, lettere `D:`/`F:` rimosse via `mountvol /d`)
    - Attivazione & SSH: `end status=1`, `LicenseStatus=1`, `PkgTempExists=False`, accesso SSH password verificato su `DevUser@192.168.0.111` (`DESKTOP-BBMGV95\devuser`)

### Versione `v33` — VBS/VTL1 `0`, SearchHost `0`, `SvcHostSplitThresholdInKB`, Pulizia Capability, Tuning NIC, Energia AC/DC & Suite Rust Nativa
Tutte le aggiunte integrate in **`_v33.iso`** (negli Hive Offline + DISM WIM + `V33-AutoSetup.ps1` + `V33-PostBootFinalize.ps1`):

1. **Eliminazione `Secure System` (`VTL1` / `VBS_Status=0`), `SearchHost.exe` & `VramRamDisk` / `ImDisk`**:
   - Disattivato completamente `Secure System` (VTL1) via `HyperVVirtualizationBasedSecurityOptout = 1`, `KeyGuard\Enabled = 0` negli hive offline e `bcdedit /set loadoptions DISABLE-VBS,DISABLE-LSA-ISO` + `vsmlaunchtype off`. **`Hyper-V` / `WSL 2` / `Docker` restano al 100% funzionanti** (`HvHost`, `vmms`, `vmcompute`, `HNS` attivi).
   - Neutralizzato `SearchHost.exe` direttamente nell'immagine offline (rinomina sicura) mantenendo operativi `StartMenuExperienceHost` ed `Everything` (`SearchHost_Procs = 0`, risparmio ~100–177 MB RAM).
   - Rimossi completamente `VramRamDisk-Manager.ps1`, `ImDisk` e `GpuRamDrive` (zero driver RAM-disk o file residui).
2. **`SvcHostSplitThresholdInKB = 0x04000000` (64 GB) & Riduzione Processi/Servizi**:
   - Impostato `SvcHostSplitThresholdInKB = 67108864` (`0x04000000`) negli hive offline `SYSTEM` e post-boot: i `svchost.exe` scendono a **`24` processi** (`441,9 MB` totali), i processi complessivi a **`62`** a riposo e i servizi in esecuzione a **`62–66`**.
   - Confermati `Stopped / Disabled`: `WSearch`, `Spooler`, `DPS`, `CDPSvc`, `dmwappushservice`, `DoSvc`, `lmhosts` (`DiagTrack` rimosso). `smphost` e `nvagent` impostati su `Manual` (`BITS` resta `AUTO_START (DELAYED)` per Windows Update).
   - **Helper stampante 1-click (`C:\Program Files\CachyWin\Toggle-Printer.ps1`)**: permette di riattivare/disattivare istantaneamente il servizio `Spooler` quando serve collegare o usare una stampante (`-Mode Enable|Disable|Status`).
3. **Rimozione Offline Windows Capabilities Inutili via DISM (Preservando `WinSxS` + Driver Rete)**:
   - Rimosse **12 Capability offline (`rc=0`)** da `install_v33.wim`: `Browser.InternetExplorer`, `Hello.Face`, `Language.Handwriting`, `Language.OCR`, `Language.Speech`, `Language.TextToSpeech`, `Media.WindowsMediaPlayer`, `Microsoft.Wallpapers.Extended`, `PowerShell.ISE`, `OneCoreUAP.OneSync`, `Print.Management.Console`, `VBSCRIPT`.
   - *Nota tecnica trasparente*: `Microsoft.Windows.Sense.Client~~~~` restituisce `-2146498523` (`CBS_E_CANNOT_UNINSTALL` — pacchetto marcato permanente su LTSC), ma ha `0` processi e `0` servizi attivi; essendo stato rimosso `VBSCRIPT`, `cscript slmgr.vbs /xpr` segnala assenza del motore `.vbs` (la verifica licenza si legge via PowerShell `SoftwareLicensingProduct` o *Impostazioni → Sistema → Attivazione*).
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
   - **Argus** (`C:\Program Files\Argus\argus.exe`, Rust + GPUI) — sostituto moderno e leggero del Task Manager.
   - **RustyFiles** (`C:\Program Files\RustyFiles\rustyfiles.exe`, Rust) — sostituto veloce di Esplora File.
   - **DigUp** (`C:\Program Files\DigUp\DigUp.exe`, Rust/Tauri) — ricerca semantica locale al posto dell'indicizzazione pesante (`SearchHost` disabilitato).
   - **WezTerm** (`C:\Program Files\WezTerm\wezterm-gui.exe` + `C:\Users\DevUser\.wezterm.lua`, Rust) — terminale GPU-accelerated al posto di Windows Terminal/conhost classico.
   - **Zed** (`%LOCALAPPDATA%\Programs\Zed\Zed.exe`, Rust + GPUI) — IDE ad alte prestazioni.
   - **Oculante** (`C:\Program Files\Oculante\oculante.exe`, Rust `egui`) — visualizzatore immagini istantaneo.
   - **Rust CLI Power Pack** (`rg.exe`, `fd.exe`, `bat.exe` in `C:\Program Files\CachyWin\bin` su `PATH`), più **Everything**, **Helium Browser** (predefinito `http`/`https`/`.pdf`, Edge assente), **7-Zip**, **Git**, **Node.js**, **Python**.

- **`_v33.iso`**: `12.180.869.120` byte (`11,34 GiB`) — SHA256 `112814f5b8e2d5552307e6f277a8f9d929e885d616873d9badf3e58735332119`
  - **`_v33_usb8g.img`**: `6.442.450.944` byte (`6,0 GiB`) — SHA256 `cfd94d9c1ce29577371c6ea4e17afe0b7fba91bb8a41c69350571c256410ffb3`
  - VM `9002` Verificata 100% offline (`link_down=1`):
    - Attivazione: `oem.log` `end status=1` (`fallback offline`, `LicenseStatus=1`), `PkgTempExists=False`, `OemRetryTaskExists=False`, `FinalizeTaskExists=False`
    - Idle verificato dopo NGEN (inclusa sessione SSH + Hyper-V/WSL/Everything/sshd/QEMU-GA/Optimizer attivi): **`1266,2 MB` RAM**, **`2,19%` CPU** (OS background < 0,5%), **`62` processi**, **`62` servizi in esecuzione** (`svchost` = `24` processi / `441,9 MB`)
    - Stato Kernel/Sicurezza/Storage: `SearchHost_Procs=0`, `SecureSystem_Procs=0`, `VBS_Status=0`, `HvHost`/`vmms`/`vmcompute`/`HNS` tutti `Running`, `CompactOS` attivo (`C:\` **`12,89 GB / 39,88 GB`** inclusa l'intera suite Rust + DevTools), `ACTIVE_AUTOLOGGERS_COUNT=7` (`SpoolerLogger` `Start=0/Enabled=0`), `SvcHostSplitThresholdInKB=0x04000000`, `SeLockMemoryPrivilege=Enabled`, `PowerMode=AC(Ultimate)`, `EnableTransparency=0`, `MemoryCompression=True`, `PageCombining=True`, `PagingFiles=C:\pagefile.sys 4096 4096`, `EDGE_EXE=False`, `Helium` default (`HeliumHTM...`), `Desktop\Dev` + `.wslconfig` presenti, zero residui e zero lettere fantasma (`D:`/`F:`).

### Tabella Comparativa Verificata (`v30` → `v33`)

| Metrica verificata (VM `9002` idle) | `_v30.iso` | `_v31.iso` | `_v32.iso` | `_v33.iso` |
| --- | --- | --- | --- | --- |
| RAM usata (`Win32_OperatingSystem`) | `1453,7 MB` | `1313,6 MB` | `1453,1 MB` | **`1266,2 MB`** *(con SSH attivo)* |
| CPU media a riposo | n/d | ~1–2% | `8,1%` *(post-boot)* | **`2,19%`** *(Settled post-NGEN)* |
| Processi totali (`svchost`) | `76` | `73` | `77` | **`62`** (`24` `svchost`, `441,9 MB`) |
| Servizi `Running` | `82` | `71` | `72–73` | **`62–66`** *(Hyper-V/WSL/SSH attivi)* |
| `SearchHost.exe` / `Secure System` | Attivi | Attivi | Attivi | **`0` / `0` (`VBS_Status=0`)** |
| AutoLogger ETW (`Start=1`) | >20 | 15+ | `8` | **`7`** (`SpoolerLogger=0` + ACL) |
| Disco `C:\` occupato (post-setup) | n/d | n/d | `12,46 GB` | **`12,89 GB`** *(con 6 app Rust + CLI)* |
| `MemoryCompression` / `PageCombining` | `False` / `True` | `True` / `True` | `True` / `True` | **`True` / `True`** |
| Capability rimosse offline (DISM) | Base LTSC | Base LTSC | Base LTSC | **`12` rimosse** (`rc=0`, `WinSxS` intatto) |
| Energia dinamica AC/DC + Large Pages | Statico | Ultimate AC | Ultimate AC | **AC/DC Dinamico + `SeLockMemoryPrivilege`** |
| Suite App Rust (Argus, RustyFiles, DigUp, WezTerm, Zed, Oculante, CLI) | No | No | No | **Tutte preinstallate offline** |

### Versione `v34` — Centro di Controllo Rust + GPUI, Tuning Adattivo all'Hardware, Rust Dev Pack, LGPO
Dettaglio completo e valutazione voce per voce: `CachyWin_v34_MasterPlan.md`.
- **`cachywin-control.exe`** (Rust + GPUI 0.2.2, 3,5 MB): GUI con 4 schede (Dashboard & Verifica, Toggle Servizi & OS, Dev/WSL2/ReFS, Hardware & UEFI BIOS) + CLI `--verify [--json --out file]`. Toggle: Stampante, Bluetooth, SMB, Hypervisor Auto/Off, Energia AC/DC, SmartTrim/EcoQoS, Argus come Task Manager, MPO, Trasparenze, IPv6, Notifiche Push, Pulizia Residui.
- **WIM offline**: rimossa la capability Notepad (sostituito da Zed) e 16 font CJK (`244,8 MB`); hive compattati; template dei Per-User Services `Start=4`; `CldFlt`/`storqosflt`/`Ndu` disabilitati, `wcifs` su Manual; `Spooler`/`bthserv`/`LanmanServer`/`BITS`/`wuauserv` su **Manual** (funzionano, 0 MB in idle); `LargeSystemCache=0`, `PoolUsageMaximum=60`, `CrashDumpEnabled=0`; AFD `65536`, `TcpTimedWaitDelay=30`, LLMNR off; `LetAppsRunInBackground=2`, SmartScreen off, DO=0; IFEO `taskmgr→Argus`, csrss IoPriority, audiodg High, Segment Heap su app Rust/dev; mouse 1:1, Flip Model, ducking audio off.
- **Adattivo al primo avvio**: `DisablePagingExecutive` solo con RAM ≥ 12 GB; `IoPageLockLimit` scalato a 16/32 GB; `SysMain` + Prefetcher spenti su SSD/NVMe, attivi su HDD; NVMe `IoQueueDepth=256`; `IDLESTATEMAX=1` + `PERFEPP=0` su AC Ultimate; PowerThrottling e CFG disabilitati sui tool dev; `bootux disabled`, `quietboot`, `timeout 0`.
- **Rete**: BBR2, porte dinamiche 10000–65535, unbind di `ms_lltdio`/`ms_rspndr`/`ms_pacer`, RSC off / RSS on, NetBIOS off, risparmio energetico PnP NIC/USB off.
- **Optimizer v34**: legge `config.json` ogni 5 s (lo scrive la GUI), SmartTrim (`EmptyWorkingSet` sulle app in background) + EcoQoS sugli helper di sistema.
- **Rust Dev Pack nel PATH**: `uv`, `uvx`, `sccache`, `eza`, `biome`, `npiperelay`, `rg`, `fd`, `bat`; `LGPO.exe` per rendere persistenti le policy; `Setup-WSL2-Docker.sh` (Docker Engine nativo in WSL2, senza Docker Desktop); Zed predefinito per i file di testo/codice, Oculante per le immagini, WezTerm nel menu contestuale.

- **`_v34.iso`**: `12.350.527.488` byte — SHA256 `7c9512da5f5e1e05ec3f8b3ff03483c2a2865c255255b8b4ff74c18f10ecec35`
  - **`_v34_usb8g.img`**: `6.442.450.944` byte — SHA256 `a649da649f504cc6ae757d4b3b76ae657579e801ad8991d83287c2194f711917`
  - VM `9002`, installazione 100% offline: `LIC=1`, `cachywin-control --verify` (come DevUser) **PASS=31 WARN=1 FAIL=0**, idle **`1267 MB` RAM, `0,86%` CPU, `60` processi, `62` servizi**, `C:` `12,87 GB`, 0 residui, nessun collegamento duplicato.

### Versione `v35` — Correzione dei 5 punti aperti di `v34`
Base: `_v34.iso` (stesso `install.swm`); cambiano solo script di primo avvio e verificatore.
- **Rete (bug reale di `v34`)**: `netsh int tcp set global ... loopbackfastpath=enabled` su LTSC 2024 (24H2) è un argomento non valido e faceva fallire **l'intero comando**: in `v34` RSC restava `enabled`, i timestamp `allowed`. In `v35` ogni parametro è un comando separato con esito nel log `V35-NetHardware.log`; Loopback Fast-Path è rimosso (non esiste più su questa build) e `initialRto` resta al default `1000 ms` (il vecchio `2000` sarebbe stato peggiorativo).
- **Verificatore `cachywin-control.exe`**: il controllo "Loopback Fast-Path" (non verificabile) è sostituito da "TCP BBR2 & Segment Coalescing" (`RSC=disabled`); titolo e riepilogo portati a `v35`. Patch a parità di lunghezza delle stringhe nell'eseguibile (la toolchain GPUI era sulla vecchia VM); sorgenti `audit.rs`/`main.rs` allineati.
- **AutoLogger ETW**: `NetCore` è di proprietà di `TrustedInstaller`, quindi in `v34` `Set-ItemProperty`/`Set-Acl` venivano negati. Nuovo `Lock-AutoLogger.ps1`: attiva `SeTakeOwnership`/`SeRestore`, prende la proprietà, scrive `Start=0/Enabled=0` per `NetCore`, `ReadyBoot`, `SpoolerLogger` e lascia Administrators=Full, SYSTEM=Read (reversibile).
- **NGEN**: la coda viene compilata per intero (decine di assembly, vedi `ngen.log`); il `0x80070002`/`rc=-1` arriva solo dopo l'ultimo assembly, perché il servizio di ottimizzazione .NET è stato rimosso dal debloat. `v35` esegue un secondo passaggio di conferma e lo scrive nel log (`All compilation targets are up to date`, `rc=0`).
- **Desktop**: rimossa l'icona `Revision Tool` (resta nel menu Start, serve al playbook ReviOS); eliminati gli script orfani `V31-PostBootFinalize.ps1` e `V34-PostBootFinalize.ps1`.
- **GUI GPUI**: verificata sull'ISO installata nella sessione di `DevUser` (finestra "CachyWin Control Center", audit completo). Il `GUI_LAUNCHED=False` di `v34` dipendeva dal test via QGA in sessione SYSTEM, non dall'app.
- Limite noto: Windows rimette `ReadyBoot` a `Start=1` a ogni avvio (anche con proprietario Administrators). La sessione gira solo durante il boot e non è attiva a desktop, quindi non pesa in idle.
- Nota: la copia di questo changelog dentro `_v35.iso` ha ancora la frase precedente su NGEN ("falso errore"); quella corretta è la voce **NGEN** qui sopra.

- **`_v35.iso`**: `12.350.535.680` byte — SHA256 `7b45c7542e6b0ec6e8444d32d14d58fbdc400e71b753e2b681a079bb63fa8ff5`
  - **`_v35_usb8g.img`**: `6.442.450.944` byte — SHA256 `73396ef40b41379c173424eca171e9a00f84ba898d5024eee2649a6e257cf286`
  - VM `9002`, installazione 100% offline (convergenza `2419 s`) + 1 riavvio di controllo: `LIC=1`, `cachywin-control --verify` (come DevUser) **PASS=32 WARN=0 FAIL=0**, idle **`1095 MB` RAM, `0,59%` CPU, `62` processi, `65` servizi**, `C:` `12,85 GB`, AutoLogger `Start=1` = `6` (`NetCore=0` persistente), ETW attivi senza `NetCore`, Desktop senza `Revision Tool`, RSC `disabled` / timestamps `disabled` / BBR2 attivo, Hyper-V (`HvHost`, `vmms`, `vmcompute`, `HNS`) `Running`, Spooler `Manual`, GUI GPUI aperta nella sessione di DevUser.