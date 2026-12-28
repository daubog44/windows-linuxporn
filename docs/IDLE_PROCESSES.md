# Processi a riposo e tagli possibili (CachyWin)

A che serve: capire **cosa gira** su una CachyWin appena avviata e dove sta la RAM, per decidere tagli sicuri.
La pagina **Avvio e servizi** di Orbit mostra ora i *Programmi che usano più memoria adesso* (top 20 per
memoria privata, numero di istanze, CPU totale), letti con `Get-Process` raggruppato per nome.

## Totali misurati (v44, VM 9002, installazione pulita offline)

- **RAM a riposo**: ~961 MB (ISO completa) / ~970 MB (netinstall) — è il **totale di sistema** (Windows,
  kernel, servizi), non di Smooth: Smooth sta sui ~25 MB.
- **Processi**: ~61. **Servizi in esecuzione**: ~60.
- Dettaglio per variante in `releases/manifest.json`.

## Chi gira a riposo (architettura CachyWin)

> Valori indicativi dall'architettura. Il **top 60 autorevole con memoria privata/CPU va catturato da p29**
> durante l'E2E (VM 9002 con autologon attivo e desktop Smooth), es.:
> `Get-Process | Group-Object ProcessName | Sort PM -desc | Select -First 60` → tabella qui sotto.

| Processo | Ruolo | Note |
|----------|-------|------|
| `System`, `Registry`, `smss`, `csrss`, `wininit`, `winlogon`, `services`, `lsass` | nucleo di Windows | non si toccano |
| `svchost` (molti, raggruppati) | i servizi di Windows | il grosso della RAM; vedi tagli sotto |
| `Memory Compression` | compressione RAM | **non toccare** (riduce la pressione di memoria) |
| `dwm` | compositore grafico | GPU; necessario |
| `smooth` | barra/Start/Alt+Tab/quick settings | ~25 MB, la shell visibile |
| `cachywin-shell` | collante shell (watchdog Smooth, sfondo, icone) | ~1–2 MB |
| `glazewm` | tiling window manager | leggero |
| `fontdrvhost`, `spoolsv`* | font / stampa | *Spooler è su richiesta (non attivo a riposo) |

Microsoft Defender è **assente** in CachyWin: nessun `MsMpEng` a riposo (vedi `docs/SECURITY.md`).

## Tagli ulteriori da valutare (con misure, su VM 9002)

Candidati a servizio **manuale/disattivato**, da provare misurando RAM/boot e verificando che non rompano nulla:

| Servizio | Taglio proposto | Rischio / verifica |
|----------|-----------------|--------------------|
| `SysMain` (SuperFetch) | già `Auto` con MMAgent per-switch (vedi `CachyWin-MemoryProfile.ps1`) | su SSD l'utilità è bassa; **non** disattivare del tutto se peggiora i tempi di avvio app |
| `Spooler` (stampa) | **su richiesta** (già così) | parte quando si stampa |
| `WebView2` / `msedgewebview2` | non residente; parte con le app che lo usano | lasciare: lo usano updater/alcune app |
| `WSearch` | già disattivato (ricerca file via `rust-search`) | ok |
| `DiagTrack`, `WerSvc`, `MapsBroker`, `RetailDemo`, `PhoneSvc` | manuale/disattivato se non già via policy | telemetria/funzioni inutili |

**Da NON toccare mai**: `BFE`, `RpcSs`/`RpcEptMapper`, `CryptSvc`, `AppXSvc`, `wuauserv`/`UsoSvc` (Windows
Update), WinRE, pagefile, **Memory Compression**. Spegnerli rompe firewall, COM/RPC, Store/Appx, servicing.

## Componenti nativi: sostituzioni valutate (raccomandazione: **non duplicare**)

Il proprietario ha chiesto di valutare alternative native. Raccomandazione: **non aggiungere doppioni** —
le categorie sono già coperte da app native/leggere:

| Alternativa proposta | Già coperto da | Raccomandazione |
|----------------------|----------------|-----------------|
| SumatraPDF | **PDFgear** (PDF predefinito) | non aggiungere (doppione) |
| ImageGlass | **Oculante** (galleria, Rust) | non aggiungere |
| mpv | **Screenbox** (audio/video) | non aggiungere |
| Notepad4 | **Blocco note di WinRust** (.txt/.log/...) | non aggiungere |
| Paint.NET | **Paint** (incluso) | opzionale da UniGetUI se serve editing avanzato |
| Clock / Calcolatrice | incluse | bassa priorità |

Già sostituiti con nativi/Rust: Task Manager → **Argus**, Explorer → **Smooth/RustyFiles**, Blocco note →
**WinRust**, ricerca → **rust-search**, impostazioni → **rust-settings**, screenshot/volume → **Smooth**,
galleria → **Oculante**.

## Da fare (p29)

- Catturare il **top 60** reale da VM 9002 (RAM privata + CPU) e incollarlo qui.
- Provare i tagli servizi sopra con snapshot e misure boot/RAM; adottare solo quelli sicuri (WU/Hyper-V/WSL2/
  Docker/stampa/BT/SMB/anti-cheat ok).
