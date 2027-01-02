# Processi a riposo e tagli possibili (CachyWin)

A che serve: capire **cosa gira** su una CachyWin appena avviata e dove sta la RAM, per decidere tagli sicuri.
La pagina **Avvio e servizi** di Orbit mostra i *Programmi che usano piu' memoria adesso* (top 20 per memoria
privata, numero di istanze, CPU totale), letti con `Get-Process` raggruppato per nome.

## Totali misurati (VM 9002, 4 GB, v47 pulita, 2026-12-30)

- **RAM a riposo: 851 MB** a 5 minuti (mediana di 3 avvii); **841 MB** con il taglio v48, **781 MB** con il taglio v49 della rete VirtIO (solo VM). Metodo e tabelle in [RAM.md](RAM.md).
- **58 processi, 60 servizi, 542 thread** a 10 minuti, desktop aperto. Somma della RAM privata: **152 MB**.
- Il vecchio dato, 932 MB con 66 processi e 239,6 MB privati, comprendeva la sonda: `WmiPrvSE` (31 MB) e `powershell` (27 MB), piu'
  le DLL che caricavano. Non va piu' usato.

## Mappa dei consumatori (10 minuti dopo l'avvio)

MB privati / working set, letti con `cachywin-memprobe`. Il working set conta piu' volte le DLL condivise: non si somma.
I numeri `svchost#N` delle vecchie tabelle cambiano a ogni avvio; qui conta il nome del servizio.

| Processo | Servizi | Priv | WS | Verdetto |
|---|---|---|---|---|
| `svchost` | `SysMain`, AudioEndpointBuilder, HvHost, NcbService, StorSvc, TextInputManagementService | 22,4 | 42,5 | tenere: compressione della memoria, audio, tastiera |
| `svchost` (netsvcs) | `wuauserv`, UsoSvc, Winmgmt, Schedule, HNS, iphlpsvc, LanmanServer, SharedAccess, Themes, UserManager, TokenBroker, Appinfo, SENS | 12,2 | 58,0 | tenere: aggiornamenti, reti WSL2/Docker, SMB, sessione. Sale a 22 durante una ricerca di aggiornamenti |
| `dwm` | compositore | 11,7 | 62,4 | tenere |
| `svchost` | EventLog, Dhcp, TimeBrokerSvc, WinHttpAutoProxySvc | 11,2 | 25,3 | tenere |
| `smooth` | barra, Start, Alt+Tab | 9,2 | 52,4 | nostro |
| `svchost` | `BFE`, `mpssvc` | 8,2 | 22,3 | non toccare: firewall |
| `svchost` | DcomLaunch, PlugPlay, Power, LSM, BrokerInfrastructure, SystemEventsBroker, DeviceInstall | 4,3 | 29,7 | nucleo |
| `svchost` | StateRepository | 4,1 | 14,9 | tenere: Impostazioni e app |
| `ctfmon` | - | 3,7 | 29,3 | tenere: tastiera, IME, emoji |
| `spoolsv` | Spooler | 3,4 | 19,6 | tenere: decisione del proprietario |
| `svchost` | EventSystem, FontCache, nsi, DispBrokerDesktopSvc | 3,2 | 14,5 | tenere |
| `MoUsoCoreWorker` | Windows Update | 3,2 | 21,6 | transitorio, non si uccide |
| `lsass` | KeyIso, SamSs | 3,1 | 18,8 | nucleo |
| `svchost` | netprofm | 3,1 | 17,7 | tenere: stato della rete |
| `svchost` | RpcSs, RpcEptMapper | 2,7 | 12,1 | non toccare |
| `sihost` | - | 2,7 | 29,0 | tenere: sessione |
| `services` | - | 2,5 | 9,5 | nucleo |
| `svchost` | CryptSvc | 2,3 | 16,9 | non toccare |
| `glazewm` | - | 2,1 | 13,7 | nostro |
| `cachywin-shell` | - | 2,0 | 26,0 | nostro |
| `svchost` per utente | cbdhsvc | 1,6 | 18,4 | tenere: appunti |
| `qemu-ga` | QEMU-GA | 1,3 | 11,8 | solo in VM |
| `WmiPrvSE` | - | 1,2 | 11,1 | residuo di un client WMI all'avvio; sparisce prima dei 20 minuti |
| `sshd` | sshd | 1,0 | 8,5 | tenere: accesso remoto ed E2E |
| `svchost` per utente | NPSMSvc | 0,9 | 14,4 | sotto soglia: controlli multimediali |
| `Registry` | - | 1,1 | 59,5 | nucleo: hive del registro mappati |

Ogni altro processo sta sotto i 2 MB privati. **Non girano** `StartMenuExperienceHost`, `ShellExperienceHost`, `TextInputHost`,
`RuntimeBroker`; dei servizi per utente girano solo i due in tabella.

### Sessioni ETW attive

| Sessione | Buffer | Verdetto |
|---|---|---|
| `IntelRST` | 2 x 5000 KB = 9,8 MB | **spenta nella v48**: la crea l'INF di Intel VMD su ogni PC |
| `RadioMgr` | 1,0 MB | sotto soglia |
| `EventLog-System`, `EventLog-Application`, `Eventlog-Security` | 0,12 MB l'una | tenere |
| `SleepStudyTraceSession` | 0,12 MB | sotto soglia |
| `WindowsUpdate_trace_log`, `UBPM`, sessioni USO | meno di 0,15 MB l'una | tenere |

### Pool non paginato: tag `HalD`

Non è un processo e non compare in Gestione attività. Erano 67 MB fissi: i buffer di ricezione della scheda VirtIO della VM. Con la v49 sono 6,5 MB.
Prove e limiti in [RAM.md, sezione 3](RAM.md#3-tagli).

### Rifare la cattura

`scripts/ram-probe.sh <etichetta> 5 10` su Proxmox. Non usare `Get-CimInstance` per il totale: vedi [RAM.md, sezione 5](RAM.md#5-come-misurare).

## Chi gira a riposo (architettura CachyWin)

| Processo | Ruolo | Note |
|----------|-------|------|
| `System`, `Registry`, `smss`, `csrss`, `wininit`, `winlogon`, `services`, `lsass` | nucleo di Windows | non si toccano |
| `svchost` (molti, raggruppati) | i servizi di Windows | il grosso della RAM; servizi non usati gia' spenti (docs/SERVICES.md) |
| `Memory Compression` | compressione RAM | **non toccare** (gestita da SysMain, riduce la pressione di memoria) |
| `dwm` | compositore grafico | GPU; necessario |
| `smooth` | barra/Start/Alt+Tab/quick settings | ~9 MB privati, la shell visibile (Smooth hybrid, senza Explorer) |
| `cachywin-shell` | collante shell (watchdog Smooth, sfondo, icone) | ~1-2 MB |
| `glazewm` | tiling window manager | ~2 MB |
| `rs` / `rust-search` (a richiesta) | ricerca file NTFS | ~10-12 MB quando attivo; 0 a riposo se chiuso |
| `fontdrvhost`, `spoolsv` | font / stampa | `Spooler` resta attivo (Automatic Delayed Start), non on-demand |

Microsoft Defender e' **assente** in CachyWin: nessun `MsMpEng` a riposo (vedi `docs/SECURITY.md`).

## Tagli ulteriori da valutare (con misure, su VM 9002)

| Voce | Stato v46 | Nota |
|------|-----------|------|
| `SysMain` | **Automatic** (tenuto) | gestisce Memory Compression e page combining; prefetch spento su SSD |
| `Spooler` | **attivo**, Automatic (Delayed Start) | scelta v46: niente on-demand, il guadagno era irrisorio |
| `WSearch` | disattivato; **rimozione completa in v46** | ricerca file via `rust-search`; rimuovere componente/pacchetti solo se i test passano |
| `wscsvc`, `SecurityHealthService` | disattivati in v46 | Windows Security Center off (Defender assente, `SecHealthUI` rimossa, firewall in Orbit) |
| `WebView2` / `msedgewebview2` | non residente | parte con le app che lo usano |
| `DiagTrack`, `WerSvc`, `MapsBroker`, `RetailDemo`, `PhoneSvc` | gia' spenti | telemetria/funzioni inutili |

**Da NON toccare mai**: `BFE`, `RpcSs`/`RpcEptMapper`, `CryptSvc`, `AppXSvc`, `wuauserv`/`UsoSvc` (Windows
Update), WinRE, pagefile, **Memory Compression**.

## Componenti nativi: sostituzioni valutate (raccomandazione: **non duplicare**)

| Alternativa proposta | Gia' coperto da | v46 |
|----------------------|-----------------|-----|
| ImageGlass | Oculante (galleria, Rust) | valutare come sostituto unico (niente doppioni); se ok via Oculante |
| SumatraPDF | PDFgear | non aggiungere |
| mpv | Screenbox | non aggiungere |
| Notepad4 | Blocco note di WinRust | non aggiungere |
| Paint.NET | Paint | nessuna app opzionale: Paint resta se presente |
| Camera / Orologio / Registratore vocale | pacchetti ufficiali Store CDN | **scaricati e verificati** (SHA-256 del catalogo Store) ma **non integrati in v46** — rinviati a v47 (dipendenze framework pesanti); vedi `docs/STORE.md` |
| UI ridondanti (`resmon`, `perfmon`, `taskschd.msc`, `WF.msc`, `firewall.cpl`, `cleanmgr`) | Argus/Orbit/FluentCleaner | nascoste in v46 (`docs/SYSTEM_SLIM.md`) |

Gia' sostituiti: Task Manager -> **Argus**, Explorer -> **Smooth/RustyFiles**, Blocco note -> **WinRust**,
ricerca -> **rust-search**, impostazioni -> **rust-settings**, screenshot/volume -> **Smooth**, galleria -> **Oculante**.
