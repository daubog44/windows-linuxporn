# Barra e scrivania (v44)

La barra di sistema è **Smooth** 0.5.0 (GPL-3.0, [sorgenti](https://github.com/fursonek/smooth)), al posto della barra di WinRust.
La sessione la tiene `cachywin-shell`, un piccolo programma nostro, al posto di Explorer.

| Parte | Chi la fa |
| --- | --- |
| Barra, Start, Alt+Tab, impostazioni rapide, appunti (Win+V), ricerca (Win+S), cattura (Stamp) | Smooth |
| Sfondo, icone del desktop, Win+E/D/I/P, Win+Ctrl+T, Win+Maiusc+T, autoavvii, sorveglianza di Smooth | `cachywin-shell` |
| Finestre affiancate | GlazeWM |
| Ricerca di file in tutto il disco e comandi (Alt+Spazio, Win+R) | rust-search |

La barra mostra app, data, memoria, CPU e area di notifica. Le altre isole sono spente.
Tutte le combinazioni: [SHORTCUTS.md](SHORTCUTS.md).

**Perché resta rust-search.** Smooth cerca i file attraverso Windows Search, che qui è spento perché indicizza di continuo.
rust-search legge l'indice NTFS e trova i file subito. Win+S resta per app, impostazioni e web.

## Una sola shell

Dalla v44 c'è solo questa: i modi `explore` e `rollback` e la barra di WinRust non ci sono più. Explorer resta in Windows e si apre da
solo se Smooth non parte. Per rimettere la shell (da amministratore, vale dal prossimo accesso e solo per l'utente che lo esegue):

```
& 'C:\Program Files\CachyWin\CachyWin-Smooth.ps1' -Mode hybrid
```

Gli altri account tengono Explorer. A riposo su VM 9002 con 4 GB (misura della v42): 907 MB, 60 processi; 926 MB a 10 minuti.

## Se qualcosa non va

- Smooth si chiude: `cachywin-shell` lo riavvia. Dopo tre chiusure ravvicinate, o se `smooth.exe` manca, rimette Explorer da solo.
- Schermo senza barra: Ctrl+Maiusc+Esc apre Argus; da lì una nuova attività `explorer.exe`.
- Se si chiude a forza `cachywin-shell`, Windows non lo riapre: Smooth resta, icone e scorciatoie tornano al prossimo accesso.
- Stato: `%LOCALAPPDATA%\CachyWin\shell-state.txt`. `orbit --verify`, sezione "Barra e scrivania", controlla ogni pezzo.

## Icone sul desktop

`cachywin-shell` disegna i file del Desktop dell'utente e di quello pubblico. Le icone si spostano trascinandole. Sul tasto destro:
nuova cartella, collegamento Web, terminale, mostra icone, ordina, temi, impostazioni schermo; su un'icona: apri, esegui come
amministratore, elimina (nel Cestino).

**Collegamenti Web**: nome e indirizzo di un router, un NAS o un server. Senza finestra:
`CachyWin-WebLink.ps1 -Name NAS -Url https://nas.local`.

## Scelte tecniche

- **Impostazioni e app dello Store** hanno bisogno di Explorer per aprirsi. `cachywin-shell` ascolta l'errore di Windows, avvia
  `ShellAppRuntime.exe` (componente di Windows) e riapre l'app. La prima apertura è più lenta e restano occupati circa 80 MB fino
  alla disconnessione.
- **Win+P**: il pannello di Windows non compare senza Explorer, quindi c'è un menu con le stesse quattro scelte.
- **Win+Ctrl+T**: GlazeWM riporta ogni finestra al livello normale quando cambia il fuoco; `cachywin-shell` la rimette sopra.
- **Aggiornamenti**: il controllo interno di Smooth è spento (`updates = false`). Le versioni nuove passano dal catalogo firmato.

- **Notifiche di Windows**: il servizio è spento da tempo (Orbit, *Notifiche push*). Un programma che aspetta la conferma di una
  notifica può bloccarsi: succedeva a Text Grab, che ora è configurato per non inviarne.

## Temi e sfondi

Dieci temi in Orbit, *Aspetto*: Fluent Dark + vetro (predefinito, applicato al primo avvio), Liquid Glass, Catppuccin Mocha e Macchiato, Rosé
Pine, Aurora, Brace, Tokyo Night, Minimal, Fluent chiaro. Quattordici sfondi 4K originali. **Colori dal tuo sfondo** ricava accento e sfondo
dall'immagine sul desktop in circa 2 secondi e non lascia processi accesi. File di configurazione: [dotfiles](../dotfiles/README.md).

Non inclusi: sfondi animati, pacchetti di icone e cursori, loghi di avvio (richiedono di
modificare file firmati da Microsoft).

## Consumo di `cachywin-shell`

Dalla 0.4.2 aspetta gli eventi invece di ricontrollare ogni 1,5 secondi. A riposo, 60 secondi su VM 9002:

| | 0.4.1 | 0.4.2 |
| --- | --- | --- |
| cicli di CPU | 163,3 milioni | 50,1 milioni |
| tempo di CPU | 78 ms | 0 ms |
| letture di file | 42 | 2 |
| errori di pagina | 7216 | 1085 |
| memoria privata residente | 2284 KB | 2528 KB |

Un tema chiude Smooth apposta: dalla 0.4.2 non conta come crash e la barra torna in circa 0,1 s. Prima, qualche tema di fila faceva passare a
Explorer.

## Starship

Il prompt Starship 1.28.1 è in `C:\Program Files\Starship`, la configurazione in `%USERPROFILE%\.config\starship.toml`.
È attivo in tutte le console PowerShell interattive. Gli script non lo caricano. Per spegnerlo: variabile d'ambiente dell'utente
`CACHYWIN_STARSHIP=0`.

Mostra cartella, ramo e stato di git, linguaggio del progetto, durata dei comandi lunghi e codice di errore. Utente e computer compaiono solo in
SSH o da amministratore. I simboli sono tutti in JetBrains Mono e Consolas.

Rallenta l'apertura. Mediane di 10 aperture di PowerShell 5.1 nella sessione di DevUser, VM 9002:

| Console (v44) | Primo prompt pronto |
| --- | --- |
| prompt semplice | 1308 ms |
| Starship | 1800 ms (+492 ms) |

La primissima apertura dopo un aggiornamento di Starship prepara la cache: 2,7 s.

## Non provato

PC reale, più monitor (compreso l'effetto delle scelte di Win+P), scala oltre il 100%, UAC sul desktop sicuro, anti-cheat.
