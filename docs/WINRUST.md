# WinRust come shell di sessione (v40, in sviluppo)

| Componente | Ruolo | File |
|---|---|---|
| topbar + reshell | barra, Start, area di notifica, scorciatoie Win | `C:\Program Files\topbar` |
| rust-search | ricerca NTFS, Alt+Spazio e Win+R | `C:\Program Files\rs-search` |
| rtaskmgr-win32 | Task Manager (redirect IFEO di `taskmgr.exe`) | `C:\Program Files\rtaskmgr` |
| rust-settings | impostazioni, Win+I | `C:\Program Files\rust-settings` |
| cachywin-shell | shell di Winlogon, sfondo, icone del desktop, sorveglianza, ritorno a Explorer | `C:\Program Files\CachyWin` |

In WinRust è il componente `rust-explorer` a togliere Explorer come shell. Qui non si installa (il file manager è
RustyFiles), quindi la sostituzione la fa `cachywin-shell` con `HKCU\Software\Microsoft\Windows NT\CurrentVersion\Winlogon\Shell`.
Gli altri account tengono Explorer, che resta sul disco.

## Installazione e ritorno indietro
- Al primo accesso `V36-AutoSetup.ps1` esegue `CachyWin-WinRust.ps1 -Install` (offline, da `C:\Installers\Apps`).
- `CachyWin-WinRust.ps1 -Rollback` (elevato, dalla sessione dell'utente) rimuove tutto e rimette Explorer. Provato: 21 s, task rimossi, `taskmgr` di nuovo su Argus.
- Emergenza: Ctrl+Alt+Canc, Task Manager, nuova attività, `explorer.exe`.
- Stato: `%LOCALAPPDATA%\CachyWin\shell-state.txt`, `C:\ProgramData\CachyWin\winrust-last.json`, log in `C:\ProgramData\plugin-launcher\install.log`.

## Provato su VM 9002
Accesso, barra, Start, Alt+Spazio, Win+R, Win+E, Win+I, Ctrl+Maiusc+Esc, tiling GlazeWM, autostart, sfondo, WSL2 + Docker,
ritorno automatico a Explorer senza `topbar.exe`, `-Rollback` e reinstallazione.

## Icone sul desktop (v41)
Le disegna `cachywin-shell` sopra lo sfondo: i file di `Desktop` dell'utente e di `C:\Users\Public\Desktop`, in ordine alfabetico, sul monitor
principale e nello spazio lasciato dalla barra. Doppio clic apre; il tasto destro offre Apri, Esegui come amministratore, Elimina (nel Cestino) e,
sullo sfondo, **Crea collegamento Web**, Apri cartella Desktop, Aggiorna. Un file aggiunto o tolto si vede subito.
Non ci sono trascinamento, posizioni libere, selezione multipla e tastiera: per quello c'e' RustyFiles.

Alternative scartate: il *native desktop* di WinRust tiene Explorer in esecuzione e richiede `rust-explorer`, che prende il posto di
RustyFiles e cambia servizi di Windows. Disegnarle qui non aggiunge processi: `cachywin-shell` resta tra 0,8 e 2,3 MB di memoria privata residente (prima 2,6), con CPU media 0,10% (prima 0,08%).

Icone create dal setup: Helium, RustyFiles, WezTerm, Lite XL, Zed, Everything, Argus, DigUp, CachyWin Control, Backup (apre CachyWin Control
sulla pagina giusta); **Backrest Backup** arriva con la sua installazione. Il modello di installazione svuota il desktop dai collegamenti al primo
accesso: `V36-AutoSetup.ps1` rimette alla fine quelli spariti. Sui PC gia' installati si copiano dal menu Start.

**Collegamenti Web**: tasto destro sul desktop, menu Start o CachyWin Control (Toggle) -> *Crea collegamento Web*: nome e indirizzo, per esempio
`https://192.168.1.10:8006` per Proxmox. Si aprono nel browser predefinito. Senza finestra: `CachyWin-WebLink.ps1 -Name NAS -Url https://nas:5001`.

## Impostazioni di Windows e app Store
Senza Explorer la loro attivazione fallisce (`0x80040900`, evento TWinUI 5961). `cachywin-shell` ascolta quell'evento: al primo
errore avvia `ShellAppRuntime.exe` (componente di Windows) e riapre l'app. La prima apertura richiede ~10 s (~45 s per le altre app Store) e il programma chiamante può mostrare un errore. Da lì restano occupati ~80 MB fino alla disconnessione.

## Non provato
Installazione pulita da ISO, golden e netinstall, PC reale, più monitor e scala oltre il 100% (anche per le icone), *Esegui come amministratore* dal menu delle icone, UAC su desktop sicuro, anti-cheat.
Dalla v41 WezTerm si apre anche sulla VM (disegno software quando manca una GPU: `docs/APP_CONFIG_AUDIT.md`).

## Aggiornare WinRust
Scaricare `WinRust.exe`, confrontare l'hash con `manifest.txt` della release, metterlo in `iso/assets/Installers/Apps/WinRust-<versione>.exe`
e aggiornare versione e SHA256 in `CachyWin-WinRust.ps1`, `iso/build-v36.sh` e `iso/verify-v36.sh`.
