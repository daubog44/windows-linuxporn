# Scorciatoie da tastiera

La stessa lista si trova in Orbit, pagina **Scorciatoie**, dove si può cercare. La fonte è
`control/cachywin-control/src/shortcuts.txt`; un test controlla che questa guida la contenga tutta.

Le combinazioni di GlazeWM si cambiano in `%USERPROFILE%\.glzr\glazewm\config.yaml`, quelle del terminale in
`%USERPROFILE%\.wezterm.lua`. Nessuna usa Ctrl+Alt: sulle tastiere italiane è AltGr (`@ # [ ]`).

## Barra e sistema (Smooth)

| Tasti | Cosa fa |
| --- | --- |
| Win | Menu Start: scrivi subito per cercare app, file recenti e impostazioni |
| Win+1 ... Win+9 | Apre o porta avanti l'app in quella posizione della barra |
| Win+A | Impostazioni rapide: volume, luminosità, Wi-Fi, Bluetooth, audio |
| Win+B | Icone dei programmi in background |
| Win+S | Ricerca |
| Win+V | Cronologia degli appunti |
| Win+Q | Dettagli di memoria e processore |
| Alt+Tab | Passa da una finestra all'altra |
| Stamp, Win+Maiusc+S | Cattura dello schermo: area, finestra o tutto |

## Scrivania (cachywin-shell)

| Tasti | Cosa fa |
| --- | --- |
| Win+E | Apre RustyFiles |
| Win+D | Mostra il desktop; di nuovo, riporta le finestre |
| Win+I | Impostazioni di Windows |
| Win+P | Schermo esterno: duplica, estendi, solo uno |
| Win+R, Alt+Spazio | Ricerca veloce di file e comandi in tutto il disco (rust-search) |
| Win+Ctrl+T | Tiene la finestra sempre in primo piano |
| Win+Maiusc+T | Copia il testo da qualsiasi punto dello schermo (Text Grab) |
| Ctrl+Maiusc+Esc | Argus, il gestore delle attività |

## Finestre affiancate (GlazeWM)

| Tasti | Cosa fa |
| --- | --- |
| Alt+H J K L | Sposta il fuoco a sinistra, giù, su, destra |
| Alt+Maiusc+H J K L (o frecce) | Sposta la finestra |
| Alt+U P, Alt+O I | Restringe o allarga, alza o abbassa |
| Alt+R | Modalità ridimensiona: frecce, poi Esc |
| Alt+V | Cambia la direzione dell'affiancamento |
| Alt+T | Affianca o libera la finestra |
| Alt+Maiusc+Spazio | Finestra libera, al centro |
| Alt+F | Schermo intero |
| Alt+M | Riduce a icona |
| Alt+X | Passa il fuoco fra affiancate e libere |
| Alt+Maiusc+Q | Chiude la finestra |
| Alt+1 ... Alt+9 | Va all'area di lavoro |
| Alt+Maiusc+1 ... 9 | Porta la finestra nell'area di lavoro |
| Alt+A, Alt+S | Area di lavoro precedente, successiva |
| Alt+Maiusc+A S D F | Sposta l'area di lavoro su un altro schermo |
| Alt+Maiusc+P | Sospende le scorciatoie di GlazeWM (di nuovo, le riattiva) |
| Alt+Maiusc+R | Rilegge la configurazione |
| Alt+Maiusc+E | Chiude GlazeWM fino al prossimo accesso |

## App veloci (GlazeWM)

| Tasti | Cosa fa |
| --- | --- |
| Alt+Invio | Terminale WezTerm |
| Alt+E | RustyFiles |
| Alt+B | Browser Helium (con i flag per la memoria, `cachywin-helium.exe`) |
| Alt+N | Blocco note |
| Alt+C | Orbit |

## Terminale (WezTerm)

| Tasti | Cosa fa |
| --- | --- |
| Ctrl+C | Copia se c'è una selezione, altrimenti interrompe |
| Ctrl+V | Incolla |
| Ctrl+Maiusc+D | Divide a destra |
| Ctrl+Maiusc+E | Divide in basso |
| Ctrl+Maiusc+frecce | Passa da un riquadro all'altro |
| Ctrl+Maiusc+Z | Ingrandisce il riquadro |
| Ctrl+Maiusc+W | Chiude il riquadro |
| Ctrl+Maiusc+T | Nuova scheda |
| Ctrl+Maiusc+L | Menu: PowerShell, Claude Code, cmd, WSL |
