# Processi a riposo e tagli possibili (CachyWin)

A che serve: capire **cosa gira** su una CachyWin appena avviata e dove sta la RAM, per decidere tagli sicuri.
La pagina **Avvio e servizi** di Orbit mostra i *Programmi che usano piu' memoria adesso* (top 20 per memoria
privata, numero di istanze, CPU totale), letti con `Get-Process` raggruppato per nome.

## Totali misurati (VM 9002, installazione pulita offline)

- **RAM a riposo**: **~932 MB** (v47, ISO completa, riavvio pulito + 10 min di riposo) — in linea con v44/v45/v46
  (~917-970 MB). E' il **totale di sistema** (Windows, kernel, servizi), non di Smooth: i processi CachyWin sommano
  ~15 MB (Smooth ~9, cachywin-shell ~2, glazewm ~2).
- **Processi**: ~66. **Servizi in esecuzione**: ~65.
- Dettaglio per variante in `releases/manifest.json`.

## Top processi a riposo (RAM privata / working set / CPU) — cattura reale v47

**Cattura reale (QGA, VM 9002, ISO completa `_v47.img` convergente, E2E 2026-12-29, commit `8e01c3d`, VM da 4 GB).**
Due letture: subito dopo la convergenza, a uptime 12 min, **usedMB=1102** per la coda di servicing (`TiWorker`,
`TrustedInstaller`) e la manutenzione appena eseguita; dopo un riavvio pulito e **10 minuti di riposo** scende a
**usedMB=932 (< 1 GB), liberi 3097, 66 processi, 65 servizi, somma RAM privata 239,6 MB** — valore rappresentativo, in linea
con la v46 (~917 MB). I processi di CachyWin restano minuscoli: **smooth 9 MB**, **cachywin-shell 2,1 MB**, **glazewm 2,2 MB**.

Primi per RAM privata a regime (MB priv / WS): `WmiPrvSE#1` 31/48 (parte della sonda WMI), `powershell` 27/72 (la sonda
stessa), `svchost#2` 23/44, `svchost#6` 16/66, `dwm` 13/63, `svchost#3` 13/27, **`smooth` 9/52**, `svchost#10` 8/22,
`lsass` 4,2/22, `provtool` 4,1 (coda provisioning primo avvio), `MoUsoCoreWorker` 3,8 (Windows Update), `ctfmon` 3,7,
`spoolsv` 3,5/20 (Spooler resta attivo), `glazewm` 2,2, `cachywin-shell` 2,1, `qemu-ga` 1,3 (solo in VM). Nessun processo di
gioco/telemetria/OneDrive/Edge residente a riposo. La RAM a riposo non e' peggiorata con il driver pack v47 (DriverStore a
disco 738 MB, 0 MB a riposo).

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
