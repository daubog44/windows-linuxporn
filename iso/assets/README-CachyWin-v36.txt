Windows 11 IoT LTSC 2024 - CachyWin v36 (Rust/GPUI Control Center, Zero-Touch Maintenance & Self-Healing)
==========================================================================================================
1) Centro di Controllo & Verificatore Nativo (Rust + GPUI):
   - Icona Desktop: "CachyWin Control" (lancia C:\Program Files\CachyWin\cachywin-control.exe come Admin).
   - CLI verifica rapida: cachywin-control.exe --verify [--json --out report.json]
   - Dashboard: KPI sistema + esito ULTIMO TASK SETTIMANALE (stato, MB recuperati, durata, drift vs golden,
     prossima esecuzione, ultimo self-heal WU) + pulsanti "Esegui Manutenzione Ora" / "Esegui Self-Heal Ora".
   - Toggle grafici inclusi: Stampante (Spooler), Bluetooth, SMB, Hypervisor (WSL2 <-> Bare-Metal),
     Energia AC/DC, SmartTrim & EcoQoS, Argus Task Manager, MPO, DWM Trasparenze, IPv6, Push.

2) Manutenzione Zero-Touch e Self-Healing (v36):
   - Task settimanale "CachyWin-Maintenance" (domenica 03:30, SYSTEM, solo PC in idle, StartWhenAvailable):
       DISM StartComponentCleanup, pulizia SoftwareDistribution\Download, Temp, archivi CBS >14gg,
       TRIM C:, log System/Application 8 MB, riapplica LGPO, audit drift vs golden snapshot.
       Esito in C:\ProgramData\CachyWin\maintenance-last.json (+ log C:\Windows\Logs\CachyWin-Maintenance.log).
   - Task event-driven "CachyWin-SelfHeal-WU" (Event ID 19/43 WindowsUpdateClient):
       riapplica policy WU/EdgeUpdate/SystemRestore, LGPO, profilo servizi e lock AutoLogger.
       Esito in C:\ProgramData\CachyWin\selfheal-last.json (+ log C:\Windows\Logs\CachyWin-SelfHeal.log).
   - Policy: ExcludeWUDriversInQualityUpdates=1, TargetReleaseVersion=24H2, NoAutoUpdate=0,
     EdgeUpdate lock, System Restore off (DisableSR=1), WPBT bloccato, Device Metadata off, log cap 8 MB.
   - Esecuzione manuale immediata: CachyWin Control -> "Esegui Manutenzione Ora" oppure
     schtasks /Run /TN CachyWin-Maintenance (PowerShell Admin).

3) Suite App Rust & Dev CLI Power Pack (100% offline & gratuita):
   - File Manager   : RustyFiles
   - Task Manager   : Argus (anche Ctrl+Shift+Esc / taskmgr.exe)
   - Terminale GPU  : WezTerm
   - Ricerca File   : DigUp (AI semantica locale) + Everything
   - Editor / IDE   : Zed (predefinito su .txt, .md, .json, .rs, .py, .ps1, .yml, .ts)
   - Visualizzatore : Oculante (predefinito immagini .png, .jpg, .bmp, .gif, .avif, .tiff)
   - Browser        : Helium (predefinito http/https/pdf; Edge e Defender rimossi)
   - Rust CLI (PATH): uv, uvx, sccache, rg, fd, bat, eza, biome, npiperelay

4) Configurazione Cargo veloce (sccache): gia' scritta in %USERPROFILE%\.cargo\config.toml e nel profilo
   Default (nuovi utenti); lld-link.exe si aggiunge solo se viene incluso LLVM:
   [build]
   rustc-wrapper = "sccache"
   [target.x86_64-pc-windows-msvc]   # opzionale, solo con LLVM/lld-link
   linker = "lld-link.exe"

5) Docker nativo in WSL 2 senza Docker Desktop (offline, con npiperelay preinstallato):
   - Distro "CachyWin-Ubuntu" gia' importata da C:\ProgramData\CachyWin\WSL\ (wsl.msi 3.0.5, Ubuntu base
     24.04.5, Docker Engine statico 29.10.2, immagine hello-world) - funziona senza rete.
   - Setup-WSL2-Docker.sh (in questa cartella/Desktop\Dev) usa il bundle offline; fallback apt solo se assente.
   - Esempio: wsl -d CachyWin-Ubuntu -e docker run --rm hello-world

6) Chiusura audit v36 (v36 final):
   - NVIDIA GUID classe display 11ce corretto + NVIDIA Profile Inspector (bin\nvidiaProfileInspector.exe)
     con import silenzioso del profilo .nip solo su GPU NVIDIA.
   - UsoSvc (Update Orchestrator) su Manual (Windows Update funzionante), Spooler/vmms/WSLService Automatic (Delayed Start). RustyFiles = file manager predefinito (Explorer resta la shell). EdgeCore e System32\Microsoft-Edge-WebView rimossi (~1,25 GB).
   - PrintScreenKeyForSnippingEnabled=1 (Snipping Tool unico), DoHPolicy=1 (DoH consentito), profilo
     Default ereditato (.wslconfig, .wezterm.lua, .gitconfig, .cargo, menu WezTerm).
   - CachyWin Control v36 final: 41 check in --verify, profilo energia letto da config.json.
