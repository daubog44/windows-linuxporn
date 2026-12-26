# Audit delle configurazioni app (v41)

Misure su VM 9002 (v40 golden, 4 vCPU, 4 GB, video virtuale senza GPU). Memoria = privata; CPU = a riposo, salvo dove indicato.
Il criterio: si cambia solo cio' che una misura o un errore dimostra; il resto resta com'e', con il motivo.

## Cambiato

| Cosa | Prima | Dopo | Come |
|---|---|---|---|
| **Traffico localhost (TCP)** | scambio richiesta/risposta da 200 KB: **fermo dopo 0,4 MB** (timeout 8 s) | **100 MB in 0,35 s** | `Tune-NetworkHardware.ps1`: CUBIC (predefinito di Windows) al posto di BBR2, difettoso su 24H2 con il loopback a MTU grande. Il self-heal corregge le installazioni esistenti |
| Avvio servizio Veeam (effetto del punto sopra) | mai (`StartPending` all'infinito) | 4 s | idem |
| **Avvio di PowerShell** (3 prove) | 1970 / 1477 / 1550 ms | **481 / 491 / 487 ms** | WinRust aggiungeva al profilo utente un blocco che cercava `zoxide` in tutti i moduli e ridefiniva `cat`: `CachyWin-WinRust.ps1` lo toglie |
| **WezTerm senza GPU** (VM, driver non ancora installato) | nessuna finestra: OpenGL troppo vecchio | si apre in 1,2 s, 0% CPU | `wezterm.lua`: WebGpu software a 30 fps **solo** se tutte le schede sono `Cpu`. Con una GPU vera resta OpenGL |
| WezTerm, nuovi utenti | copia ridotta della configurazione | modello completo | `V36-PostBootFinalize.ps1` |
| Policy LGPO | il finalizer riscriveva il file spedito con una copia interna | resta il file spedito (la copia e' solo di riserva) | `V36-PostBootFinalize.ps1` |

Costo di WezTerm senza GPU: 404 MB privati, perche' disegna via software. Con una GPU quella parte non si carica; non misurato su PC reale.

## Misurato e lasciato com'e'

| Componente | Memoria | Avvio -> finestra | Perche' non si tocca |
|---|---|---|---|
| CachyWin Optimizer | 0,9 MB | - | gia' minimo |
| cachywin-shell | 2,6 MB, 0,08% CPU | - | gia' minimo |
| GlazeWM (+ reshell) | 3,7 MB | - | gia' minimo |
| WinRust: topbar / rs / rs-launcher | 12 / 9,3 / 3,2 MB, 0,04% CPU | - | e' la shell; niente da spegnere senza perdere funzioni |
| rtaskmgr / rust-settings | 9,8 / 15,4 MB | 150 / 429 ms | veloci |
| Everything | 22,6 MB | 363 ms | nessun client residente: si apre e si chiude |
| MPC-HC | 9,5 MB | 1443 ms | leggero |
| RustyFiles | 28,5 MB | 1332 ms | nessuna opzione utile |
| Argus | 76 MB | 672 ms | aperto solo a richiesta |
| CachyWin Control | 20,6 MB | 234 ms | - |
| Lite XL | 12,6 MB | 5305 ms alla **prima** apertura dopo il boot | lettura da disco a freddo di file compressi LZX: toglierla costerebbe spazio su ogni PC |
| Zed | 108 MB | 4639 ms | senza GPU disegna via software; le opzioni sono gia' quelle leggere |
| Helium | 389 MB, 9 processi | 5360 ms | isolamento dei siti: ridurre i processi indebolisce la sicurezza |

I tempi di Zed, Helium e Lite XL sono prime aperture, quindi il caso peggiore.

## Scorciatoie

- **AltGr non attiva GlazeWM** (provato): AltGr+E scrive `€`, Alt+E apre RustyFiles. Tutti i programmi richiamati da GlazeWM sono registrati.
- WinRust usa Win e Alt+Spazio, GlazeWM usa Alt e Alt+Maiusc, WezTerm usa Ctrl+Maiusc: nessuna sovrapposizione tra loro.
- **Resta una sovrapposizione**: in Zed Alt+Maiusc+frecce (duplica riga / espandi selezione) lo prende GlazeWM per spostare le
  finestre. Non cambiato: sono i tasti scelti per il tiling. Chi preferisce Zed puo' togliere le frecce da `config.yaml`: restano H J K L.

## Ambiente di sviluppo

Controllati PATH, git, editor, Node, Python, uv, sccache e profilo PowerShell: nessuna voce di PATH inesistente, percorsi lunghi attivi,
git con impostazioni moderne ed editor Zed. **Nessuna modifica.** Scelte lasciate:
- **Rust, Docker e gh non sono preinstallati**: Rust si installa da rustup.rs (`~/.cargo/config.toml` e' gia' pronto con sccache);
  Docker sta in WSL (`Setup-WSL2-Docker.sh`).
- Niente zoxide, fzf o moduli di completamento: ognuno rallenta ogni apertura del terminale. Tab apre gia' un menu e freccia su cerca nella cronologia.
- Policy, servizi e task: `--verify` senza anomalie; l'unico task nuovo e' `CachyWin-UpdateCheck`, settimanale.

## Non misurato
PC reale con GPU, piu' monitor, batteria.
