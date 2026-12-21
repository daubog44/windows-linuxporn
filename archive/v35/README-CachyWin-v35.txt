Windows 11 IoT LTSC 2024 - CachyWin v35 (Rust/GPUI Control Center & Universal Tuning)
========================================================================================
1) Centro di Controllo & Verificatore Nativo (Rust + GPUI):
   - Icona Desktop: "CachyWin Control" (lancia C:\Program Files\CachyWin\cachywin-control.exe come Admin).
   - CLI verifica rapida: cachywin-control.exe --verify [--json --out report.json]
   - Toggle grafici inclusi: Stampante (Spooler), Bluetooth, SMB, Hypervisor (WSL2 <-> Bare-Metal),
     Energia AC/DC, SmartTrim & EcoQoS, Argus Task Manager, MPO, DWM Trasparenze, IPv6, Push.

2) Suite App Rust & Dev CLI Power Pack (100% offline & gratuita):
   - File Manager   : RustyFiles
   - Task Manager   : Argus (anche Ctrl+Shift+Esc / taskmgr.exe)
   - Terminale GPU  : WezTerm
   - Ricerca File   : DigUp (AI semantica locale) + Everything
   - Editor / IDE   : Zed (predefinito su .txt, .md, .json, .rs, .py, .ps1, .yml, .ts)
   - Visualizzatore : Oculante (predefinito immagini .png, .jpg, .bmp, .gif, .avif, .tiff)
   - Browser        : Helium (predefinito http/https/pdf; Edge e Defender rimossi)
   - Rust CLI (PATH): uv, uvx, sccache, rg, fd, bat, eza, biome, npiperelay

3) Configurazione Cargo veloce (lld-link + sccache) -> copia in %USERPROFILE%\.cargo\config.toml:
   [build]
   rustc-wrapper = "sccache"
   [target.x86_64-pc-windows-msvc]
   linker = "lld-link.exe"

4) Docker nativo in WSL 2 senza Docker Desktop (con npiperelay preinstallato):
   Vedi Setup-WSL2-Docker.sh e wsl.conf.template in questa cartella (o lancia da CachyWin Control -> Dev, WSL2).
