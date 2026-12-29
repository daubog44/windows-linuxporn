# App incluse (v43)

Una sola app per funzione, tutte installate senza rete al primo accesso. L'elenco vero è `iso/assets/windows/appstore-catalog.json`:
ogni voce ha indirizzo ufficiale, dimensione e SHA-256, controllati quando si prepara la ISO, all'installazione e a ogni aggiornamento.

| App | Versione | Licenza | A cosa serve | MB | Provato su VM 9002 |
| --- | --- | --- | --- | --- | --- |
| [Smooth](https://github.com/fursonek/smooth) | 0.5.0 | GPL-3.0 | Barra, Start, cattura dello schermo | 3 | tutte le funzioni, vedi SHELL.md |
| [Starship](https://starship.rs/) | 1.28.1 | ISC | Prompt del terminale in WezTerm | 5 | prompt e tempi |
| [RustyFiles](https://github.com/gelenmedya/rustyfiles) | 1.3.4 | MIT | Gestore dei file (Win+E) | 44 | apertura, cartelle, Win+E |
| [Screenbox](https://github.com/huynhsontung/Screenbox) | 0.25.1 | GPL-3.0 | Audio e video | 171 | riproduzione da doppio clic |
| [NanaZip](https://github.com/M2Team/NanaZip) | 7.0.1935.0 | MIT | Archivi | 12 | apertura di un archivio |
| [FluentWeather](https://github.com/Gabboxl/FluentWeather) | 2.1.0 | GPL-3.0 | Meteo | 129 | apertura dal menu Start |
| [PDFgear](https://www.pdfgear.com/) | 3.0.2 | Gratuito, proprietario | PDF | 140 | apertura di un PDF |
| [LosslessCut](https://github.com/mifi/lossless-cut) | 3.70.2 | GPL-2.0 | Tagliare video senza ricodifica | 145 | apertura |
| [LocalSend](https://localsend.org/) | 1.19.1 | Apache-2.0 | File fra dispositivi della rete locale | 19 | apertura; regole firewall |
| [Upscayl](https://upscayl.org/) | 2.15.0 | AGPL-3.0 | Ingrandire immagini | 249 | ingrandimento reale con Vulkan software ([GPU_VULKAN.md](GPU_VULKAN.md)) |
| [Filee](https://github.com/KnifeLemon/Filee) | 2.8.0 | MIT | Convertire file, anche dal tasto destro | 298 | md in docx, odt, rtf e tex in docx con Pandoc, anche da un altro utente |
| [Windows App Runtime](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads) | 2.7.2 | Microsoft | Richiesto da Text Grab e FluentInfo | 120 | installazione senza rete |
| [Text Grab](https://github.com/TheJoeFin/Text-Grab) | 4.17.1 | MIT | Copiare testo dallo schermo (Win+Maiusc+T) | 182 | copia del testo in italiano |
| [FluentInfo](https://github.com/ubuntuegor/FluentInfo) | 1.26.10.0 | MIT | Informazioni su un file audio o video | 8 | installazione senza rete e apertura; non provato con un file. La voce nel menu del tasto destro c'è solo in Explorer |
| [Krokiet](https://github.com/qarmin/czkawka) | 12.0.2 | GPL-3.0 | File doppi e immagini simili | 27 | apertura |
| [FluentCleaner](https://github.com/builtbybel/FluentCleaner) | 26.12.26 | MIT | Pulizia a richiesta | 1 | apertura (versione Classic) |
| [RustDesk](https://rustdesk.com/) | 1.5.5 | AGPL-3.0 | Assistenza remota | 26 | apertura |
| [UniGetUI](https://github.com/Devolutions/UniGetUI) | 2027.1.0 | MIT | **Il negozio**: winget, npm, pip, uv, cargo | 40 | ricerca (70 risultati da 5 gestori), installazione e rimozione di jq |
| [Obsidian](https://obsidian.md/) | 1.16.2 | Gratuito, proprietario | Note Markdown | 239 | apertura del vault di esempio ([NOTES.md](NOTES.md)) |
| [Claude Code](https://claude.com/claude-code) | 2.1.358 | Proprietario | Assistente nel terminale ([guida](CLAUDE_CODE.md)) | 313 | avvio, plugin, `claude doctor`; senza accesso |
| [RTK](https://github.com/rtk-ai/rtk) | 1.4.0 | Apache-2.0 | Accorcia l'output per Claude | 6 | hook e comandi |
| [GitHub CLI](https://cli.github.com/) | 2.108.0 | MIT | `gh` | 15 | avvio |
| [Vulkan Runtime](https://vulkan.lunarg.com/) | 1.4.370.0 | Apache-2.0 | Loader Vulkan e `vulkaninfo` | 18 | installazione senza rete |
| [Mesa lavapipe](https://github.com/mmozeiko/build-mesa) | 26.3.3 | MIT | Vulkan senza GPU | 12 | Upscayl su VM senza GPU |

Già presenti e confermate: Argus, DigUp, Helium, Zed, WezTerm, Oculante, GlazeWM, [WinRust](WINRUST.md) (Blocco note, ricerca, disco),
Git, Node.js, Python e gli strumenti da riga di comando in Rust.

## App predefinite

| Tipo di file | App |
| --- | --- |
| testo, configurazioni, log | Blocco note di WinRust |
| codice | Zed |
| immagini | Oculante |
| audio e video | Screenbox |
| PDF | PDFgear |
| archivi | NanaZip |
| pagine web | Helium |

Le imposta `CachyWin-FileAssoc.ps1` per l'utente e per i nuovi account; il controllo è in `orbit --verify`.

> **v46 — ImageGlass vs Oculante:** valutata la sostituzione del visore immagini con ImageGlass. Decisione:
> **restare su Oculante** (Rust, Vulkan, leggero, già integrato e provato) e **non** aggiungere ImageGlass in
> v46 — ImageGlass porta la dipendenza .NET/WebView e un secondo visore significherebbe un doppione (contro la
> regola «nessuna app opzionale/doppione»). Rivalutare in v47 solo se emerge un vantaggio concreto, con prova
> affiancata su VM/PC; in tal caso ImageGlass **sostituirebbe** Oculante, non si aggiungerebbe.

## Il negozio è UniGetUI

Il Microsoft Store non c'è, e Orbit non ha più una pagina App Store. Per tutto ciò che non è incluso si usa **UniGetUI** (menu Start, oppure
Orbit, *Aggiornamenti*). Contiene `pinget`, un client winget che funziona da solo: per questo WinGet di Microsoft (219 MB) non è nella ISO.
Scoop non è incluso: UniGetUI lo riconosce se lo installi.

I programmi della tabella si aggiornano da Orbit, *Aggiornamenti*, alla versione provata. **Ripristina** rimette quelli che mancano.

## Installate ma non configurate

- **Obsidian**: apre un vault di esempio in `Documenti\Note`.
- **UniGetUI**: niente avvio automatico, icona residente, statistiche o aggiornamento da sé.
- **RustDesk**: nessun accesso non presidiato finché non lo si attiva nell'app.
- **Veeam Agent, Backrest e restic** non sono nella ISO: si installano da Orbit ([BACKUP.md](BACKUP.md)).

LocalSend riceve solo su reti private e di dominio. Su una rete pubblica Windows chiede il permesso.

## Tolte nella v42

| Tolta | Al suo posto |
| --- | --- |
| Lite XL | Blocco note di WinRust |
| Everything | rust-search |
| 7-Zip | NanaZip |
| MPC-HC | Screenbox |
| Strumento di cattura di Windows | cattura di Smooth (Stamp) |

EarTrumpet, EcoPaste e Kopia non sono installati: volume e appunti li dà Smooth, i backup restic. Foto, Xbox Game Bar, Widget e Meteo
di Microsoft mancavano già nell'immagine di base; mancano anche **Orologio, Fotocamera e Registratore vocale**: LTSC non li contiene e
sono distribuiti solo dallo Store.

## Aggiungere o aggiornare un'app

1. Cambiare la voce nel catalogo: versione, `url`, `sha256`, `size`.
2. `scripts/fetch-apps.sh` sull'host scarica e controlla i file in `/root/cachywin-apps`; `scripts/update-publish.sh index` aggiorna l'indice.
   FluentInfo è solo nel Microsoft Store e i suoi collegamenti scadono: il file si scarica, senza account, con
   `node --use-system-ca scripts/fetch-store-msix.mjs 9N949BZL5KM2 x64 FluentInfo_1.26.10.0_x64.msix` e si copia in `/root/cachywin-apps`.
   Lo script confronta lo SHA-256 con il catalogo pubblico dello Store. Per lo stesso motivo Orbit non può riscaricarla.
3. Provarla sulla VM con `CachyWin-AppStore.ps1 -Setup -From <cartella>`.

Sul PC, le versioni nuove arrivano col catalogo firmato ([UPDATES.md](UPDATES.md)) e si installano da Orbit, *Aggiornamenti*.
