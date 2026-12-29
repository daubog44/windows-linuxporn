# CachyWin vs Windows 11 IoT Enterprise LTSC 2024 standard — riepilogo completo modifiche

Base di partenza: `en-us_windows_11_iot_enterprise_ltsc_2024_x64_dvd_f6b14814.iso` (build 26100.1742),
poi micro-win/ReviOS come base debloated. Tutto ciò che segue è **in aggiunta** a quella base ed è
tracciato nelle versioni v12 → v43.

## A. Installazione e boot
- ISO ibrida UEFI+BIOS con `efisys_noprompt.bin` (zero "premi un tasto"), GRUB chainloader UEFI,
  seconda partizione GPT FAT32 appesa (USBEFI) sincronizzata con `_usb8g.img`.
- Unattend generato a runtime (`sources\oem\prep.cmd` + `tpl_*.part`): partizionamento automatico,
  `DevUser` (admin, password lab `DevWin11!2026`), autologon, no OOBE/account MS/BitLocker, OpenSSH
  Server automatico su porta 22.
- Cartella OEM del proprietario (`sources/oem/oem.ps1` + `sources/oem/pkg/oem-provision.exe`):
  eseguito all'avvio; esito atteso `LicenseStatus=1`.
- Driver in `sources\$OEM$\$1\Drivers_Extra`: 6 pacchetti fisici (Wi-Fi/Bluetooth/LAN) e 14 VirtIO, vedi `docs/DRIVERS.md`; NetKVM (rete virtio dal primo boot, anche
  dopo reboot); bundle `virtio-win-guest-tools` disattivato in FirstLogon (il suo MSI fallito rimuoveva netkvm).

## B. Debloat / OS surface (hive offline + ReviOS 26.10 CLI)
- Rimossi: Edge, OneDrive, Defender (servizi+residui), Teams, Xbox, Photos, DevHome, YourPhone,
  telemetria/CEIP, AI (Windows Copilot components), Windows Media Player legacy, IE, VBSCRIPT, PowerShell ISE,
  OCR/Speech/TTS/Handwriting, OneSync, Print Management Console, Wallpapers extended, Notepad (v39: nessun Notepad/Notepad++; testo semplice = Blocco note di WinRust, codice = Zed), Windows Media Player legacy (v39: feature `MediaPlayback` disattivata, player = Screenbox),
  16 font CJK (244.8 MB), 12 capability DISM (rc=0), WinSxS AI components, vari task pianificati rumorosi.
- `SearchHost.exe` rinominato (0 processi), `VBS/Secure System` disattivato ma Hyper-V/WSL2/Docker funzionanti.
- Per-user services (`CDPUserSvc`, `WpnUserService`, `OneSyncSvc`, …) su Disabled; `SvcHostSplitThresholdInKB=64 GB`
  → `svchost` ~24 processi; `hwschmode=2` HAGS; GameDVR off; SmartScreen off; telemetria 0.
- `ExcludeWUDriversInQualityUpdates`, `TargetReleaseVersion=24H2`, EdgeUpdate lock, System Restore off,
  WPBT off, Device Metadata off: vedi `docs/MAINTENANCE.md`.

## C. Prestazioni / kernel / memoria (v30→v35 + v36)
- `Win32PrioritySeparation=38`, `GlobalTimerResolutionRequests=1`, `ThreadDpcEnable=1`, `DistributeTimers=1`,
  `IRQ8Priority=1`, `PowerThrottlingOff=1`, `tscsyncpolicy enhanced`, `disabledynamictick yes`,
  `hypervisorlaunchtype auto` + `vsmlaunchtype off` + `DISABLE-VBS,DISABLE-LSA-ISO`.
- `SvcHostSplitThresholdInKB=0x04000000`, `LargeSystemCache=0`, `PoolUsageMaximum=60`, `CrashDumpEnabled=0`,
  `DisablePagingExecutive=1` solo se RAM≥12 GB, `IoPageLockLimit` scalato 16/32 GB (adattivo hardware).
- MMAgent: MemoryCompression + PageCombining ON; ApplicationLaunchPrefetching/PreLaunch/OperationAPI OFF
  (v37: un cmdlet per switch, riapplicato da SelfHeal/Maintenance via `CachyWin-MemoryProfile.ps1`);
  v37: `SysMain` **Automatic su ogni disco** (gestisce lo store Memory Compression), `EnablePrefetcher=0` su
  SSD/NVMe/virtuale e `2` su HDD; pagefile **dinamico** `1024 MB → RAM` (clamp 4–16 GB) invece del fisso 4096 MB.
- v37 servizi on-demand: `vmms`, `WSLService`, `ssh-agent`, `ShellHWDetection` su Manual; `WalletService`,
  `PhoneSvc`, `SmsRouter`, `perceptionsimulation`, `WSAIFabricSvc`, `McpManagementService`, `workfolderssvc`,
  `RetailDemo` Disabled; `WlanSvc` Automatic solo se c'è un adattatore Wi-Fi; `sshd` raggiungibile solo su
  rete Private/Domain su hardware fisico.
- v37 residui rimossi: provisioned `SecHealthUI`, feature PowerShell 2.0 e Work Folders, `rootfs.tar.gz` WSL
  già importato (`Sense.Client` è un pacchetto CBS permanente: non rimovibile, `0x800f0825`).
- v38 task pianificati: 45 task di funzioni rimosse/inutilizzate disattivati (non cancellati) da `CachyWin-MemoryProfile.ps1` (attivi 141 -> 103 su VM 9002); WU/USO, ora, licenze, TPM, certificati, TRIM, WinRE e WWAN/Wi-Fi restano attivi.
- v38 associazioni file: `CachyWin-FileAssoc.ps1` registra in HKLM testo/codice/immagini/media e unisce le voci di Helium in `C:\ProgramData\CachyWin\DefaultAssoc.xml` (policy `DefaultAssociationsConfiguration`); ripara `txtfile` e i verbi Edit di .bat/.cmd/.reg/.inf rimasti puntati a notepad.exe assente.
- v40-v41 shell: **WinRust topbar** al posto di Explorer per l'utente di setup, tramite `cachywin-shell.exe` in `HKCU\...\Winlogon\Shell` (Explorer resta di riserva); `taskmgr.exe` -> `rtaskmgr-win32`. Dettagli in `docs/WINRUST.md`.
- v40 disco: LZX sulle cartelle statiche delle app (`CachyWin-DiskCompact.ps1`); WinSxS e `Windows\` esclusi (install pulita: C: 11,95 → 10,01 GB, +205 MB LZX su 15/15 cartelle).
- **v42 shell: Smooth 0.5.0** con `cachywin-shell` 0.4.1, senza Explorer; Explorer pronto come riserva (`docs/SHELL.md`). `taskmgr.exe` -> Argus.
- v44 shell: tolti i modi `explore` e `rollback` e la barra di WinRust.
- v42 servizi: altri cinque spenti (`docs/SERVICES.md`). Strumento di cattura di Windows rimosso.
- v42 aspetto: cinque temi e cinque sfondi (`CachyWin-Theme.ps1`), predefinito "Fluent Dark + vetro"; il tema decide anche la trasparenza.
- v39 app preconfigurate: `CachyWin-AppConfig.ps1` (policy Helium Memory Saver massimo + zen/tab verticali, Zed, WezTerm, GlazeWM) per l'utente di setup e `C:\Users\Default`; **GlazeWM** (tiling WM Rust) avviato a ogni logon.
- `CachyWin-Optimizer.exe` (v38: **Rust**, exe 0,2 MB, ~1 MB privati invece dei ~15 MB della build .NET; sorgente `control/cachywin-optimizer`, il `.cs` resta come ripiego): AC=Ultimate Performance + timer 0.5 ms + SmartTrim
  (EmptyWorkingSet app in background) + EcoQoS; DC=Bilanciato e timer rilasciato.
- `SeLockMemoryPrivilege` concesso (large pages 2 MB); `StorNVMe` IdlePowerMode=0, IoLatencyCap=0,
  IoQueueDepth=256, MaxTransferSize=1 MB, NVMe Idle Timeout 0 ms, NOPPME=0; CompactOS XPRESS4K.
- NTFS: disablelastaccess, disable8dot3, memoryusage=2, disableencryption=1, encryptpagingfile=0,
  DisableDeleteNotify=0, MaximumTunnelEntries=0, mftzone 2.
- IRQ tuning dinamico (`Enable-IrqTuning.ps1`, MSI mode, affinità fuori dal core 0, USB policy), MSI mode.
- Rete: CUBIC (fino a v40 BBR2, che su 24H2 bloccava il traffico localhost), RSC off, RSS on, timestamp/ECN/nonsack off, dynamic ports 10000-65535, AFD 65536,
  TcpTimedWaitDelay 30, NetBIOS off, LLMNR off, unbind ms_llldio/ms_rspndr/ms_pacer, NIC hardware tuning
  (EEE/Green/Flow Control/Moderation off), `.wslconfig` mirrored + dnsTunneling + autoProxy + sparseVhd.
- GPU/audio: TDR 10 s, HAGS, DWM transparency off, mouse 1:1, flip model, audio ducking off,
  NVIDIA per-app profile `.nip` + P2 state, MPO toggle, `UserGpuPreferences` (dove applicabile).
- ETW: 15 AutoLogger disattivati, `NetCore`/`SpoolerLogger` lock ACL TrustedInstaller-safe, 6 attivi a idle.

### Tweak del kernel esaminati per la v44

Letti su VM 9002 (installazione v43) o negli script. Nessuno è nuovo e il beneficio di ciascuno **non è stato misurato**.

| Voce | Stato |
| --- | --- |
| `disabledynamictick` | già `Yes`; su un portatile può consumare più batteria |
| `tscsyncpolicy` | già `Enhanced` |
| `useplatformclock`, `useplatformtick` | assenti, cioè il valore di Windows: forzarli può rallentare la lettura dell'ora |
| `Win32PrioritySeparation` | già 38 |
| `disablelastaccess`, `disable8dot3` | già attivi |
| HAGS | già attivo, si cambia da Orbit |
| Piano energetico | già Ultimate Performance con la corrente |
| VBS e mitigazioni della CPU | già spente dalla v35: **riduce la sicurezza**, da rivalutare sui PC con dati importanti |

HAGS e MPO non si possono misurare su VM 9002, che ha solo *Microsoft Basic Display Adapter*: restano da provare su un PC vero.

**Pagefile**, VM 9002 con 4 GB, una prova per modo dopo il riavvio; il programma di prova chiede e riempie 5000 MB:

| Modo | File all'avvio | Memoria richiedibile | 5000 MB | Agente dopo il riavvio |
| --- | --- | --- | --- | --- |
| **dinamico, 1024-4096 MB (attuale)** | 1024 MB | 5052 MB, cresce | riuscito, 8,8 s | 25 s |
| fisso, 4096 MB | 4096 MB | 8124 MB | riuscito, 9,3 s | 30 s |
| gestito da Windows | 1408 MB | 5436 MB, cresce | riuscito, 7,9 s | 25 s |
| assente | nessuno | 4028 MB | **fermo a 3335 MB** | 25 s |

Resta il dinamico: le differenze di tempo sono piccole per una prova sola, e occupa 3 GB in meno del fisso. Senza pagefile i programmi
finiscono la memoria prima.

## D. App e toolchain (100% offline nella ISO)
- Browser: Helium (default http/https/pdf via UserChoice+GPO), Edge assente.
- Rust/GPUI: **Orbit** (ex CachyWin Control, 0.45.0, Rust + GPUI 0.2.2, tredici pagine — dalla v45 anche Sicurezza e Giochi, verify CLI),
  **Argus** (task manager, sostituisce Taskmgr via IFEO), **RustyFiles**, **DigUp**, **Zed** (editor default),
  **WezTerm**, **Oculante**, Git, Node.js, Python 3.14, QEMU-GA.
- v45: `aria2c.exe` (download multi-connessione con SHA-256), **Scoop** offline per-utente (main+extras), firewall gestito
  (INetFwPolicy2) e backup/rollback driver (pnputil); tre artefatti ISO (raw `.img` / ISO9660 / netinstall) senza doppio payload.
- v42, dal catalogo offline (`docs/APPS.md`): Smooth, Starship, Screenbox, NanaZip, FluentWeather, PDFgear, LosslessCut, LocalSend, Upscayl, Filee,
  Text Grab, Krokiet, FluentCleaner, RustDesk, UniGetUI, Obsidian; FluentInfo dalla v44. Tolti Lite XL, Everything, 7-Zip, MPC-HC.
- v43: Claude Code 2.1.358 (senza accesso), RTK 1.4.0, GitHub CLI, Vulkan Runtime e Mesa lavapipe; UniGetUI è il negozio, Microsoft Store e
  pagina App Store assenti; 10 temi, 14 sfondi 4K, dotfiles con copia e ritorno; WSL si spegne da solo quando non serve.
- Rust Dev Pack in `C:\Program Files\CachyWin\bin` + PATH: uv, uvx, sccache, rg, fd, bat, eza, biome, npiperelay.
- WSL2/Docker: feature Hyper-V/Containers/VirtualMachinePlatform/WSL pre-abilitate, script `Setup-WSL2-Docker.sh`,
  `wsl.conf.template`, `.wslconfig` dinamico (memoria = 50% RAM), Dev Drive ReFS opzionale, large pages.
- LGPO.exe + `cachywin_lgpo.txt` (policy ARSO/telemetria/DeliveryOptimization/SmartScreen/Chrome/Chromium).

## E. Manutenzione nel tempo (v36, nuovo)
- Task settimanale `CachyWin-Maintenance` + task event-driven `CachyWin-SelfHeal-WU` (Event 19/43),
  golden snapshot, drift audit, re-apply LGPO/policy, cleanup DISM/temp/CBS, TRIM, log cap 8 MB.
- Dashboard GPUI: esito ultimo task settimanale + drift + prossima esecuzione + self-heal.
- v41: updater firmato dei componenti CachyWin (`docs/UPDATES.md`), task settimanale `CachyWin-UpdateCheck`; backup a richiesta con
  Veeam Agent Free e restic/Backrest (`docs/BACKUP.md`), non inclusi nella ISO; icone del desktop disegnate da `cachywin-shell` e
  collegamenti Web (`docs/SHELL.md`).

## F. Metriche verificate (VM 9002, 4 GB RAM, 40 GB disco)

| Metrica | v30 | v31 | v32 | v33 | v34 | v35 | v36 |
|---|---|---|---|---|---|---|---|
| RAM idle (MB) | 1453.7 | 1313.6 | 1453.1 | 1266.2 | 1267 | 1095 / 1084* | **1079 (post-reboot) / 1105 (SSH)** |
| CPU idle | n/d | ~1-2% | 8.1% post-boot | 2.19% | 0.86% | 0.59% | ~1% (nessuna regressione misurabile) |
| Processi | 76 | 73 | 77 | 62 | 60 | 62 | **68 (SSH)** |
| Servizi running | 82 | 71 | 72-73 | 62-66 | 62 | 65 | **69** |
| Disco C: usato | n/d | n/d | 12.46 GB | 12.89 GB | 12.87 GB | 12.85 GB | **14.83 GB** |
| AutoLogger Start=1 | >20 | 15+ | 8 | 7 | 8 | 6 | **6** |
| `--verify` | n/d | n/d | n/d | n/d | PASS 31 WARN 1 | PASS 32 WARN 0 FAIL 0 | **PASS 41 WARN 0 FAIL 0** |

\* 1095 MB subito dopo il test e2e, 1084 MB con SSH/QGA attivi. Le cifre esatte v36 sono in
`releases/manifest.json` e nel changelog.
