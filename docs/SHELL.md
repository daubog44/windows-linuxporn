# Barra e scrivania (v42)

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

## Cambiare modo

Da Orbit, pagina Ottimizzazioni, voce *Barra e scrivania*, oppure da PowerShell come amministratore:

```
& 'C:\Program Files\CachyWin\CachyWin-Smooth.ps1' -Mode hybrid     # predefinito: Smooth, senza Explorer
& 'C:\Program Files\CachyWin\CachyWin-Smooth.ps1' -Mode explore    # Explorer, con la barra Smooth
& 'C:\Program Files\CachyWin\CachyWin-Smooth.ps1' -Mode rollback   # Explorer con la barra di WinRust, senza Smooth
```

Il cambio vale dal prossimo accesso e riguarda solo l'utente che lo esegue. Gli altri account tengono Explorer.

| Modo (VM 9002, 4 GB, a riposo) | RAM usata | Processi |
| --- | --- | --- |
| v41, barra WinRust | 932 MB | 62 |
| **hybrid** | 907 MB; 926 MB a 10 minuti con tutte le app della v42 | 60 |
| explore | 1069 MB | 66 |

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

## Starship

Il prompt Starship 1.28.1 è in `C:\Program Files\Starship`, la configurazione in `%USERPROFILE%\.config\starship.toml`.
È attivo **solo in WezTerm**, perché rallenta l'apertura. Mediane di 10 aperture di PowerShell 5.1 in una console vera, VM 9002:

| Console | Primo prompt pronto |
| --- | --- |
| senza profilo | 606 ms |
| profilo CachyWin, prompt semplice | 1105 ms |
| profilo CachyWin, Starship | 1495 ms (+390 ms) |

Per scegliere, variabile d'ambiente dell'utente `CACHYWIN_STARSHIP`: `1` in ogni console, `0` mai.

## Non provato

PC reale, più monitor (compreso l'effetto delle scelte di Win+P), scala oltre il 100%, UAC sul desktop sicuro, anti-cheat.
