# Processi a riposo e tagli possibili (CachyWin)

A che serve: capire **cosa gira** su una CachyWin appena avviata e dove sta la RAM, per decidere tagli sicuri.
La pagina **Avvio e servizi** di Orbit mostra i *Programmi che usano piu' memoria adesso* (top 20 per memoria
privata, numero di istanze, CPU totale), letti con `Get-Process` raggruppato per nome.

## Totali misurati (v44/v45, VM 9002, installazione pulita offline)

- **RAM a riposo**: ~961 MB (ISO completa) / ~970 MB (netinstall) - e' il **totale di sistema** (Windows,
  kernel, servizi), non di Smooth: Smooth sta sui ~25 MB.
- **Processi**: ~61. **Servizi in esecuzione**: ~60.
- Dettaglio per variante in `releases/manifest.json`.

## Top processi a riposo (RAM privata / working set / CPU) — cattura reale v46

**Cattura reale (QGA, VM 9002, netinstall v46 convergente, E2E 2026-12-29, commit `e89abc8`, VM da 4 GB, uptime 12 min).**
Totale: **usedMB=1095, liberi 2934, processi 68, servizi in esecuzione 65, somma RAM privata 314 MB.** I 1095 MB includono
la coda di servicing WinSxS (`TiWorker`, `TrustedInstaller`) ancora attiva a 12 min; sull'ISO completa a regime la RAM a
riposo scende a ~**917 MB** (< 1 GB). I processi di CachyWin sono minuscoli: **smooth 9,5 MB**, **cachywin-shell 2,1 MB**,
**glazewm 2,7 MB**, **CachyWin-Optimizer 0,1 MB**.

Primi per RAM privata (MB priv / WS): `WmiPrvSE` 31/48, `svchost#2` 28/48, `powershell` 27/72 (la sonda stessa), `dwm` 27/73,
`svchost#23` 23/43, `svchost#3` 16/56, `StartMenuExperienceHost` 14/78, `svchost#5` 14/28, **`smooth` 9,5/53**, `svchost#10` 8/22,
`lsass` 6/24, `ctfmon`/`sihost`/`Registry`/`ShellHost` ~4, `spoolsv` 3,6/20 (Spooler resta), `TiWorker`/`TrustedInstaller`
(servicing), `glazewm` 2,7, `cachywin-shell` 2,1, `qemu-ga` 1,6 (solo in VM). Nessun processo di gioco/telemetria/OneDrive/Edge
residente a riposo.

### Metodo (per rifare la cattura)

Il top 60 autorevole si legge sulla VM 9002 pulita (desktop Smooth, nessuna app aperta) con:

```powershell
Get-CimInstance Win32_PerfRawData_PerfProc_Process |
  Where-Object { $_.Name -notin '_Total','Idle' } |
  Group-Object Name |
  ForEach-Object { [pscustomobject]@{
      Processo = $_.Name; Istanze = $_.Count
      PrivMB  = [math]::Round((($_.Group | Measure-Object WorkingSetPrivate -Sum).Sum)/1MB,1)
      WsMB    = [math]::Round((($_.Group | Measure-Object WorkingSet -Sum).Sum)/1MB,1)
      CpuSec  = [math]::Round((($_.Group | Measure-Object PercentProcessorTime -Sum).Sum)/100,0) } } |
  Sort-Object PrivMB -Descending | Select-Object -First 60 | Format-Table -AutoSize
```

La VM 9002 e' stata occupata dalla E2E v45 (blocco Secure Boot CA 2023 in diagnosi) e la cattura verra'
incollata qui appena libera (p29/p30); tabella e numeri reali prima della release v46. L'host di sviluppo
(PC fisico con Chrome/MsMpEng/opencode attivi, 261 processi) non e' rappresentativo e non va usato.

## Chi gira a riposo (architettura CachyWin)

| Processo | Ruolo | Note |
|----------|-------|------|
| `System`, `Registry`, `smss`, `csrss`, `wininit`, `winlogon`, `services`, `lsass` | nucleo di Windows | non si toccano |
| `svchost` (molti, raggruppati) | i servizi di Windows | il grosso della RAM; servizi non usati gia' spenti (docs/SERVICES.md) |
| `Memory Compression` | compressione RAM | **non toccare** (gestita da SysMain, riduce la pressione di memoria) |
| `dwm` | compositore grafico | GPU; necessario |
| `smooth` | barra/Start/Alt+Tab/quick settings | ~25 MB, la shell visibile (Smooth hybrid, senza Explorer) |
| `cachywin-shell` | collante shell (watchdog Smooth, sfondo, icone) | ~1-2 MB |
| `glazewm` | tiling window manager | ~4 MB |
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

## Da fare (p29/p30)

- Catturare il **top 60** reale da VM 9002 (RAM privata/WS/CPU) e incollarlo qui; identificare i maggiori
  consumatori e valutare tagli sicuri solo con numeri.
- Provare eventuali tagli servizi con snapshot e misure boot/RAM; adottare solo quelli sicuri (WU/Hyper-V/WSL2/
  Docker/stampa/BT/SMB/anti-cheat ok).
