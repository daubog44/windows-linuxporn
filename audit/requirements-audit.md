# CachyWin — Audit richieste utente vs implementazione (fino a v35)

Data: 2026-12-18. Fonte richieste: 40 messaggi `USER_INPUT` del transcript Antigravity (`transcript_full.jsonl`), deduplicati.
Verifica fatta **leggendo gli script**, non le checkbox del MasterPlan (tutte `[ ]`) né la prosa del changelog.

**Fuori ambito (non dettagliati):** attivazione/licenza (product key, esiti A/B `end status=1` / `slmgr /xpr`, rete prima dell'attivazione); richieste non legate alla ISO (variabile `SILK_API_KEY`, `cordis.patch.yml`, opencode, rimozione Defender dal PC locale #25–27).

## Riepilogo

| Stato | Conteggio |
| --- | --- |
| DONE | 98 |
| PARTIAL | 19 |
| NOT DONE | 15 |
| SKIPPED-ON-PURPOSE | 6 |
| **Totale** | **138** |

Problemi reali trovati durante l'audit (non dichiarati nei documenti):
1. **Bug NVIDIA**: `Tune-NvidiaGpu-v34.ps1:69` usa la classe `{4d36e968-e325-**41ce**-...}` invece di `...-**11ce**-...`. Su una GPU NVIDIA reale HDCP-off, preemption e `DisableDynamicPstate` **non vengono mai scritti** (la v32 `Tune-NvidiaGpu.ps1:51` era corretta: regressione v34).
2. **Bug GPUI energia**: `actions.rs:185` attiva Ultimate con GUID fisso `c7c5c482-...`, ma il piano viene duplicato con GUID casuale (`V35-AutoSetup.ps1:349-352`). Il cambio funziona solo indirettamente, quando `CachyWin-Optimizer` rilegge `config.json`.
3. **Rischio Windows Update**: `V35-PostBootFinalize.ps1:20` mette `UsoSvc` (Update Orchestrator) su **Disabled**; con `wuauserv`/`BITS` su Manual, la scansione automatica degli aggiornamenti non parte e la pagina Windows Update può dare errore.
4. **WSL2/Docker non offline**: nessun pacchetto WSL, distro o `.deb` Docker nella ISO; `Setup-WSL2-Docker.sh` usa `apt-get`/`curl` (online).
5. Il binario `cachywin-control.exe` v35 è una patch a parità di lunghezza delle stringhe (MasterPlan:73): sorgenti e binario non sono ricompilati insieme.

Abbreviazioni: **AS** = `v35/V35-AutoSetup.ps1`, **PB** = `v35/V35-PostBootFinalize.ps1`, **NET** = `v35/Tune-NetworkHardware-v35.ps1`, **W34/W33** = `v34_offline_wim.ps1`/`v33_offline_wim.ps1`, **H32** = `v32_offline_hive.ps1`, **D30** = `dism_v30.ps1`, **NV** = `Tune-NvidiaGpu-v34.ps1`, **IRQ** = `Enable-IrqTuning.ps1`, **OPT** = `CachyWin-Optimizer-v34.cs`, **ACT/AUD/MAIN** = `cachywin-control/src/{actions,audit,main}.rs`, **MP** = `CachyWin_v34_MasterPlan.md`, **CL** = `Win11_LTSC_CachyWin_Changelog.md`, **TPL** = `tpl_3_v28.part`.

---

## App sostitutive

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| Rimuovere completamente Defender dalla ISO (#3, #4, #28) | **DONE** | D30:51 (`Default-Definitions /Remove`), D30:74-81 (servizi Wd*/Sense/MsSec=4); AS:60 `disable-defender`, AS:86 `defender-removal` | Fatto con DISM + ReviOS invece di MicroWin/NTLite |
| Rimuovere Edge e impostare Helium predefinito, automatico (#32) | **DONE** | AS:62 `remove-edge`; AS:95-110 + `Set-HeliumDefault.ps1`; D30:85-88 EdgeUpdate off | WebView2 tenuto apposta (vedi sotto) |
| Rimuovere Edge WebView2 (#38) | **SKIPPED-ON-PURPOSE** | MP riga 3 | DigUp importa WebView2; resta on-demand, 0 processi in idle |
| Sostituire SearchHost/indicizzazione con DigUp (+ Everything) (#37) | **DONE** | AS:133-137, AS:157-162; SearchHost rinominato W33:32-38, AS:439-445, PB:270-276 | Funzionamento offline del modello semantico di DigUp non verificato |
| Task Manager → Argus (#37) | **DONE** | AS:140-145; IFEO `taskmgr.exe` Debugger W34:126; toggle ACT:206 | |
| Explorer → RustyFiles (#37) | **PARTIAL** | AS:148-154 (solo copia + collegamento) | `explorer.exe` resta shell e gestore cartelle (Win+E, doppio clic su cartella). Sostituire la shell non è sicuro |
| Terminali nativi → WezTerm (#37) | **PARTIAL** | AS:165-189 (install, `.wezterm.lua`, menu contestuale solo HKCU) | conhost resta il terminale predefinito (la delega di Windows accetta solo Windows Terminal) |
| Zed come IDE veloce (#37) | **DONE** | AS:192-205 (+ associazioni .txt/.md/.rs/...) | |
| Rimuovere le app native sostituite (#38) | **PARTIAL** | Notepad rimosso W34:11; Photos/Xbox/Teams/DevHome/YourPhone AS:63-69, D30:62 | Taskmgr/Explorer/conhost restano (dipendenze di sistema): limite ragionevole |
| Rimuovere duplicati (tasto Stamp → app screenshot + Snipping Tool) (#38) | **NOT DONE** | Nessuno script tocca `ScreenClipping`/`PrintScreenKeyForSnippingEnabled` | MP riga 7 dichiara "eliminato ScreenClippingHost" senza codice corrispondente |
| Visualizzatore immagini Rust (Oculante, extra) | **DONE** | AS:208-221 | |
| Rust CLI: uv, sccache, rg, fd, eza, biome, bat, npiperelay + PATH corto e ordinato (#38) | **DONE** | AS:224-236; controllo AUD:329-347 | |
| Everything al posto dell'indicizzatore (#34) | **DONE** | AS:133-137 (servizio, no avvio automatico GUI) | |
| OneDrive, Teams, Xbox, YourPhone, DevHome rimossi (#34) | **DONE** | AS:63-69, AS:86 | |
| Software solo gratuito (#37) | **DONE** | Tutte le app incluse sono free/FOSS | |
| App Rust GPUI per gestire/abilitare/disabilitare tutto senza script PS (#38) | **PARTIAL** | MAIN + ACT: toggle Stampante, Bluetooth, SMB, Hypervisor, Energia, SmartTrim, EcoQoS, Argus, MPO, Trasparenze, IPv6, Push, pulizia residui | Bug GUID Ultimate (ACT:185); binario v35 patchato, non ricompilato (MP:73) |
| Script di verifica ottimizzazioni + residui (#38) | **DONE** | AUD (`cachywin-control.exe --verify [--json]`), PASS=32 su v35 (MP:69) | |
| Driver GPU minimale NVCleanstall (#34) | **SKIPPED-ON-PURPOSE** | README/CL (nota bare-metal) | Dipende dalla GPU fisica; non integrabile in una ISO universale |
| Shell/tool alternativi proposti (Windhawk, Komorebi/GlazeWM, Open-Shell, System Informer, mpv) (#38) | **NOT DONE** | Nessuna occorrenza negli script | Proposte del testo incollato, non richieste esplicite |

## Servizi / Kernel

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| Scheduler `Win32PrioritySeparation` 0x26 (#34) | **DONE** | AS:290; H32:41 | |
| Mitigazioni CPU `FeatureSettingsOverride/Mask=3` (#34) | **DONE** | AS:285-286 | |
| VBS/HVCI/Secure System off senza rompere WSL/Docker (#34, #37) | **DONE** | AS:266-284 (`vsmlaunchtype off`, `DISABLE-VBS`, `hypervisorlaunchtype auto`); AUD:225 | |
| `disabledynamictick`, timer 0,5 ms, `GlobalTimerResolutionRequests` (#34) | **DONE** | AS:269, AS:292; OPT:254 (`NtSetTimerResolution`) | |
| Ultimate Performance + Core Parking 0% (`CPMINCORES 100`) (#34) | **DONE** | AS:348-366 | |
| C-state `IDLESTATEMAX=1`, `PERFEPP=0` (#38) | **DONE** | AS:355-356 | Solo AC |
| Energia dinamica AC/DC (Ultimate su corrente, Bilanciato su batteria) (#37) | **DONE** | OPT:390-409; `config.json` AS:370-381 | |
| Come cambiare Ultimate dalla ISO installata (#37) | **PARTIAL** | Selettore GPUI ACT:180-190 | GUID fisso errato in ACT:185 |
| Thread Director (`HeteroPolicy`, soglie short/long) (#35) | **DONE** | AS:335-361 | |
| Memory Compression + Page Combining (#34) | **DONE** | AS:400-401; PB:82-83 | |
| Pagefile fisso 4096 MB (#34) | **DONE** | AS:407; H32:56 | |
| `SvcHostSplitThresholdInKB = 0x04000000` (#36, #37) | **DONE** | AS:276; W33:52 | 67108864 decimale = 0x04000000 |
| DiagTrack, WSearch, DPS, CDPSvc, dmwappushservice, DoSvc, WerSvc, lmhosts disabilitati (#36, #37) | **DONE** | PB:20-26; W33:82 | |
| Servizi funzionali su Manual (Spooler, bthserv, LanmanServer, BITS, wuauserv, smphost, nvagent) (#37, #38) | **DONE** | PB:14-19; W34:83-88 | Spooler senza trigger: vedi Vincoli |
| Per-User Services (CDPUserSvc, WpnUserService, OneSync, Pim, Unistore, UserData, BcastDVR) (#38) | **DONE** | W34:62-65; PB:27-36 | |
| Minifilter `CldFlt`, `storqosflt` off, `wcifs` Manual, `luafv` tenuto (#38) | **DONE** | W34:68-75 | |
| Driver `Ndu`, `GpuEnergyDrv`, `fdc`, `flpydisk`, `parport`, `scfilter` off (#38) | **DONE** | W34:68-72; PB:20 | `serial/serenum` su Manual per la console |
| `DisablePagingExecutive` (adattivo ≥12 GB), `LargeSystemCache=0` (#38) | **DONE** | PB:45-50 | |
| `PoolUsageMaximum=60`, `CrashDumpEnabled=0`, WerSvc off (#38) | **DONE** | PB:51, PB:57; W34:96-97, W34:89-91 | |
| `IoPageLockLimit` adattivo (#38) | **DONE** | PB:46, PB:52-56 | |
| AutoLogger ETW Start=0 (DiagLog, Defender, CloudExperienceHostOobe, ...) (#35) | **DONE** | PB:154-167; W33:65-75 | |
| Ultimi 3 AutoLogger (SpoolerLogger, ReadyBoot, NetCore) rimossi in modo permanente (#36, #37) | **PARTIAL** | `Lock-AutoLogger.ps1`; PB:171-175 | `ReadyBoot` torna `Start=1` a ogni avvio (MP:72, CL:191) |
| Pulizia Scheduled Tasks telemetria/diagnostica (#38) | **DONE** | PB:177-201 | |
| Precompilazione .NET NGEN (#38) | **DONE** | PB:286-303 (`confirm rc=0`, MP:63) | |
| Policy persistenti via LGPO (#38) | **DONE** | PB:207-264 | |
| Standby List cleaner (ISLC) + SmartTrim + EcoQoS (#34, #38) | **DONE** | OPT:263-307, OPT:419-431 | |
| CFG disabilitato solo su compilatori (#38) | **DONE** | PB:116-118 | |
| Power throttling escluso per tool dev (#38) | **DONE** | PB:98-115; AS:287 | |
| Large Pages `SeLockMemoryPrivilege` per DevUser (#37, #38) | **DONE** | PB:124-148 | Assegnato al gruppo Administrators (S-1-5-32-544), di cui DevUser fa parte |
| bcdedit: `bootux disabled`, `quietboot`, `timeout 0`, no `useplatformclock`, `tscsyncpolicy` (#38) | **DONE** | AS:270-274 | |
| Hypervisor Auto ↔ Off (bare-metal) su richiesta (#38) | **DONE** | AS:266; ACT:174-178 (GPUI) | |
| MMCSS: `SystemResponsiveness=10`, `NetworkThrottlingIndex`, profilo Games (#38) | **DONE** | AS:302-307; H32:104-109 | |
| IFEO: `csrss` IoPriority, `audiodg` CPU High, Segment Heap per app Win32 (#38) | **DONE** | W34:123-129 | |
| Fast Startup / ibernazione off (#38) | **DONE** | AS:328 (`powercfg /h off`) | |
| SmartScreen off, telemetria 0, GameDVR off (#38) | **DONE** | W34:109; H32:98-99; AS:298-301 | |
| Prefetcher adattivo (SSD=0, HDD=2) + SysMain (#38) | **DONE** | PB:59-71 | |
| CPU Sets per processo (ThreadPilot/Process Lasso) (#38) | **NOT DONE** | Solo EcoQoS (OPT:35-40) | |
| Blocco precaricamento `TextInputHost`/`StartMenuExperienceHost` (#38) | **PARTIAL** | Solo EcoQoS (OPT:37) | Nessuna disattivazione |
| Disattivare Performance Counters superflui (`lodctr /d`) (#38) | **NOT DONE** | — | |

## Rete

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| Server SSH nella ISO, accesso anche con password (#6, #8) | **DONE** | TPL:55 (`Setup-OpenSSH.ps1`); AS:453-454 | Verificato SSH DevUser (#29) |
| Nagle off (`TcpAckFrequency`, `TCPNoDelay`) (#34) | **DONE** | NET:42-47 | |
| Control Flow off sulla NIC (#37) | **DONE** | NET:51 (`*FlowControl`) | |
| EEE / Green Ethernet / Power Saving / Interrupt Moderation off su NIC fisiche (#37) | **DONE** | NET:50-77 | |
| RSC off, RSS on (#38) | **DONE** | NET:15-20, NET:38-39 | Corretto in v35 (in v34 l'intero `netsh` falliva) |
| TCP BBR2, heuristics off, timestamps off (#38) | **DONE** | NET:26-29 | |
| `loopbackfastpath=enabled` (#38) | **SKIPPED-ON-PURPOSE** | NET:8-13; MP:62 | Parametro inesistente su LTSC 2024 (24H2) |
| Porte dinamiche 10000–65535, `TcpTimedWaitDelay=30` (#38) | **DONE** | NET:30; W34:103 | |
| AFD `FastSendDatagramThreshold`/`FastCopyReceiveThreshold=65536` (#38) | **DONE** | W34:101-102 | |
| `MaxNegativeCacheTtl=0` (#38) | **DONE** | W34:104 | |
| LLMNR off + NetBIOS off (#38) | **DONE** | W34:105; NET:46 | |
| Unbind `ms_lltdio`, `ms_rspndr`, `ms_pacer` (#38) | **DONE** | NET:34-37 | `ms_server`/`ms_tcpip6` tenuti; IPv6 commutabile in GPUI (ACT:234) |
| Delivery Optimization solo locale (`DODownloadMode=0`) (#38) | **DONE** | W34:110; PB LGPO | |
| Risparmio energia NIC/USB off (Gestione dispositivi) (#38) | **DONE** | NET:80-91 | |
| Driver Proxmox/KVM (VirtIO) + LAN/Wi-Fi integrati (#31, #37) | **DONE** | D30:34 (boot.wim), D30:69 (install.wim) | |
| Driver chipset/NVMe/rete essenziali integrati (#34) | **PARTIAL** | Solo VirtIO + LAN/Wi-Fi | Nessun pacchetto chipset; NVMe usa `stornvme` inbox |
| DNS-over-HTTPS nativo (#38) | **NOT DONE** | — | |

## Storage

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| CompactOS XPRESS4K (#35) | **DONE** | AS:424-426; PB:310-314 | |
| `disablelastaccess`, `disable8dot3` (#35) | **DONE** | AS:417-418; H32:65-66 | |
| `memoryusage 2`, EFS off (`disableencryption`), TRIM attivo (#38) | **DONE** | AS:419-422; PB:75-79 | |
| NVMe APST/Idle Timeout 0 ms (#35) | **DONE** | AS:357-358; AS:413-414 (`IdlePowerMode=0`) | |
| `stornvme` `IoQueueDepth=256`, `MaxTransferSize=1MB` (#38) | **DONE** | AS:415-416; PB:73-74 | |
| Verifica BypassIO (#35) | **DONE** | `Check-Hardware-UEFI.ps1`:25; AUD:403 | |
| WinSxS `/ResetBase` (#35) | **DONE** | PB:305-309; H32:11 (tentativo offline) | |
| Hive offline (SYSTEM, SOFTWARE, NTUSER Default) (#35) | **DONE** | H32, W33, W34 | |
| Compattazione hive del registro (#38) | **DONE** | W34:142-167 | |
| Trimming font CJK (#38) | **DONE** | W34:15-51 (17 file, ~245 MB) | Segoe/Consolas/emoji tenuti |
| Rimozione Capability inutili via DISM (Sense.Client, IE, Hello.Face, OneSync, Speech/OCR, WMP, ISE, VBSCRIPT, Print.Management.Console, StepsRecorder, MathRecognizer) (#37, #38) | **DONE** | W33:11-29; D30:53-56 | `Sense.Client` è permanente su LTSC (CL:128) |
| `wimlib-imagex` al posto di DISM (#35) | **PARTIAL** | build_v34.sh:64-68 (solo `boot.wim`) | `install.wim` ancora con DISM su VM Windows |
| Disattivare Write-Cache Buffer Flushing (#38) | **SKIPPED-ON-PURPOSE** | MP riga 11 | Rischio corruzione NTFS senza UPS |
| Dev Drive ReFS (partizione reale o VHDX) (#38) | **PARTIAL** | MAIN:367-372 (pulsante che apre Impostazioni) | Non creato automaticamente |
| Cluster 64K / `fsutil usn deletejournal` su volumi secondari (#38) | **NOT DONE** | — | Layout con solo C:; USN serve a Everything |
| RAM-disk su RAM di sistema per TEMP (#38) | **NOT DONE** | — | ImDisk rimosso su richiesta in #37 |
| RAM-disk VRAM dinamico → poi rimosso su richiesta (#34, #36, #37) | **DONE** | Rimosso: CL:121; ACT:248 (pulizia) | |
| Pulizia lettere fantasma D:/Z: (#34) | **DONE** | PB:320-328 | |

## GPU / Input

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| MSI Mode GPU/NVMe/USB/NIC + Interrupt Affinity fuori dal Core 0 (#34, #35) | **DONE** | IRQ:33-77 | |
| HAGS (`HwSchMode=2`) (#35) | **DONE** | AS:295; W34:119 | |
| MPO commutabile (#35) | **DONE** | ACT:217-226 (GPUI) | |
| TDR `TdrDelay/TdrDdiDelay=10` (#38) | **DONE** | AS:296-297 | |
| NVIDIA: HDCP off, preemption off, P-state (#38) | **PARTIAL** | NV:69-79 | **Bug GUID `41ce`**: non si applica mai su NVIDIA reale |
| NVIDIA Profile Inspector (Force P2 off, pre-rendered 1, ReBAR per gioco) (#35, #38) | **PARTIAL** | NV:9-56 scrive solo il file `.nip` | NPI non incluso, profilo mai importato |
| Mouse 1:1 nell'hive Default (#38) | **DONE** | W34:132-135; AS:320-323 | |
| Flip Model per giochi in finestra (#38) | **DONE** | AS:324; W34:136 | |
| Effetti DWM bilanciati (trasparenze/animazioni off, ClearType e anteprime on) (#37, #38) | **DONE** | W33:89-98; AS:310-319 | |
| Audio: ducking off, `audiodg` High (#38) | **DONE** | AS:325; W34:125 | |
| Audio: miglioramenti off, 48 kHz allineato, uscite HDMI/dispositivi fantasma disabilitati (#38) | **NOT DONE** | — | Dipende dall'hardware |
| USB XHCI IMOD (#38) | **NOT DONE** | — | Richiede tool sui registri del controller |
| Dimensione Shader Cache (#38) | **NOT DONE** | — | Impostazione del driver |
| Custom Resolution Utility / EDID (#38) | **NOT DONE** | — | Dipende dal monitor |

## Dev / WSL / Docker

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| Pre-abilitare Hyper-V, WSL, VirtualMachinePlatform, HypervisorPlatform, Containers (#32) | **DONE** | D30:44-48 | |
| `.wslconfig` ottimizzato (`autoMemoryReclaim=gradual`, `sparseVhd`, memoria 50%) (#34, #38) | **DONE** | AS:487-506 | Scritto solo nel profilo di setup, non in `C:\Users\Default` |
| Cartella Dev sul Desktop (#34) | **DONE** | AS:460-467 | |
| Docker Engine/Podman in WSL2 al posto di Docker Desktop (#38) | **PARTIAL** | `Setup-WSL2-Docker.sh`; npiperelay AS:224 | Richiede internet (`apt-get`, `curl`); nessuna distro/pacchetto WSL in ISO; Podman assente |
| Kernel WSL2 personalizzato (BORE) (#38) | **NOT DONE** | — | |
| Strumenti di sviluppo offline (Git, Node, Python, 7-Zip) (#32) | **DONE** | AS:117-132 | `pwsh.msi` scaricato (fetch_v30_extra.sh:13) ma non installato |
| Linker `lld-link` + sccache in Cargo (#38) | **PARTIAL** | README-CachyWin-v35.txt (solo snippet) | LLVM non incluso, `config.toml` non scritto |
| Scoop, `xwin`/PortableBuildTools (#38) | **NOT DONE** | — | |
| `reflink` su Dev Drive (#38) | **NOT DONE** | — | Dipende dal Dev Drive |
| Verifica `_NT_SYMBOL_PATH` (#38) | **NOT DONE** | — | Di default non è impostato: impatto nullo |
| `.gitconfig` (longpaths) + modalità sviluppatore (#34) | **DONE** | AS:508-515; AS:451 | |

## Pulizia / duplicati

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| Pulizia automatica residui (C:\ReviOS, Installers, Drivers_Extra, Licenses, C:\Dev, prep.log, Temp\pkg) (#34, #37) | **DONE** | AS:558-561; PB:330-333 | |
| Collegamenti Desktop duplicati (Everything, DigUp, Argus) (#38) | **DONE** | AS:245-253; PB:334-335 | |
| Icona Revision Tool sul Desktop | **DONE** | PB:338-339 | |
| Rimuovere VramRamDisk-Manager, ImDisk, GpuRamDrive (#37) | **DONE** | CL:121 | |
| Nessuna finestra/wizard al termine (ReviOS popup, dashboard) (#30) | **DONE** | AS:548-556 (rimuove popup, RunOnce, collegamenti) | |
| Rimozione completa servizi risultati ancora presenti (#31) | **DONE** | PB:14-36; AUD | 65 servizi attivi a v35 (MP:69) |
| Tracciare tutte le modifiche in un `.md` (#35, #38) | **PARTIAL** | CL (Download) | La copia nella ISO ha la frase NGEN superata (MP:74); checkbox MP tutte `[ ]` |

## Vincoli

| Richiesta | Stato | Evidenza | Note |
| --- | --- | --- | --- |
| Tutto automatico, zero clic (#3, #6, #30) | **DONE** | run_v35_e2e.sh (convergenza 2419 s senza input) | |
| Tutto offline, incluse le app alternative (#30, #38) | **PARTIAL** | Installer in `$OEM$\Installers` | Eccezioni: WSL distro/Docker (online) |
| La stampante deve funzionare (#38) | **PARTIAL** | Spooler Manual PB:14-19; avvio da GPUI ACT:153-158 | Spooler senza trigger: per aggiungere una stampante bisogna prima avviarlo dalla GUI. Non testato con stampante reale |
| Docker/WSL2 devono funzionare (#34, #38) | **PARTIAL** | D30:44-48; AS:266; AUD:231 (solo servizi HvHost/vmms/vmcompute/HNS) | Nessun test end-to-end `wsl` + container offline |
| Windows Update e WinSxS integri (#36) | **PARTIAL** | WinSxS: solo `/ResetBase` (PB:305) | `UsoSvc` Disabled (PB:20) blocca la scansione automatica |
| ISO universale, adattiva all'hardware (#38) | **DONE** | RAM PB:42-56, SSD/HDD PB:59-71, QEMU AS:255-259, batteria OPT:237-246, CPU IRQ:8-24, NVIDIA NV:58 | NVIDIA guasto per bug GUID |
| Patchare sia la ISO sia l'immagine img (#2) | **DONE** | build_v35.sh:54-68 | |
| Niente amputazioni stile Tiny11/Nano11 (WinSxS integro) (#36) | **DONE** | Nessuna rimozione di WinSxS/stack core | |
| Sistema usabile come un Windows Home/Pro (#36) | **DONE** | Servizi funzionali su Manual, Paint/Snipping tenuti | |
| Ottimizzazioni UEFI/BIOS applicate dall'installazione (#37) | **SKIPPED-ON-PURPOSE** | MP riga 21; `Check-Hardware-UEFI.ps1` | Il firmware non è scrivibile da OS/ISO; solo audit e checklist |
| Usare NTLite/MicroWin (#3, #31) | **SKIPPED-ON-PURPOSE** | D30, H32, W33, W34 | Sostituiti da DISM + hive offline (scriptabili su Proxmox) |
| Automatizzare offline l'AME Wizard / playbook ReviOS (#31) | **DONE** | AS:54-82 (`TrustedUninstaller.CLI`) | |
| Mantenere GRUB e spiegarlo (#32) | **DONE** | build_v30.sh:231 (chainloader UEFI) | |

---

## Da fare in v36 (sicuri: non toccano stampante, WSL2/Docker, Windows Update, WinSxS)

1. **Correggere il GUID NVIDIA** in `Tune-NvidiaGpu.ps1` (`41ce` → `11ce`) e verificare con una chiave Class finta in VM.
2. **GPUI energia**: in `actions.rs::set_power_mode` leggere `ultimatePlanGuid` da `config.json` invece del GUID fisso; **ricompilare** `cachywin-control.exe` dai sorgenti (niente più patch binarie).
3. **`UsoSvc` su Manual** invece di Disabled (Update Orchestrator), così Windows Update funziona; verificare che la pagina Windows Update esegua una scansione.
4. **Stampante**: aggiungere un trigger di avvio allo Spooler (o Automatico ritardato) mantenendo 0 MB in idle quando possibile; testare con "Microsoft Print to PDF" e una stampante di rete.
5. **WSL2/Docker offline**: includere il pacchetto WSL (`wsl.msi`) e una rootfs (es. Debian/Ubuntu `.tar`) da importare con `wsl --import`, più i `.deb` di Docker Engine per `Setup-WSL2-Docker.sh` senza rete; aggiungere un test e2e `wsl -e docker run hello-world` da immagine locale.
6. **Profilo Default**: scrivere `.wslconfig`, `.wezterm.lua`, `.gitconfig`, menu "Open in WezTerm" (HKLM/Default) così anche i nuovi utenti li ereditano.
7. **Duplicato screenshot**: un solo tool (`PrintScreenKeyForSnippingEnabled=1` nell'hive Default, Snipping Tool unico) e controllo nel verificatore.
8. **Cargo veloce**: generare `%USERPROFILE%\.cargo\config.toml` con `sccache` (già incluso); `lld-link` solo se viene incluso LLVM.
9. **NVIDIA Profile Inspector**: includerlo e importare il `.nip` solo se c'è una GPU NVIDIA (dopo il punto 1).
10. **Documentazione**: aggiornare il changelog nella ISO (frase NGEN) e spuntare le checkbox del MasterPlan secondo questo audit.
11. Facoltativi a basso rischio: policy DoH in modalità "consentito" (non obbligatoria); installare `pwsh.msi` già scaricato; associazione RustyFiles per le cartelle come toggle GPUI reversibile (non predefinita).
