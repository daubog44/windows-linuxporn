# App incluse (v42)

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
| [Upscayl](https://upscayl.org/) | 2.15.0 | AGPL-3.0 | Ingrandire immagini | 249 | apertura; **ingrandimento non provato**: serve una GPU con Vulkan |
| [Filee](https://github.com/KnifeLemon/Filee) | 2.8.0 | MIT | Convertire file, anche dal tasto destro | 298 | apertura; motori ffmpeg e Ghostscript; Pandoc installato ma non provato a parte |
| [Windows App Runtime](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads) | 2.7.2 | Microsoft | Richiesto da Text Grab | 120 | installazione senza rete |
| [Text Grab](https://github.com/TheJoeFin/Text-Grab) | 4.17.1 | MIT | Copiare testo dallo schermo (Win+Maiusc+T) | 182 | copia del testo in italiano |
| [Krokiet](https://github.com/qarmin/czkawka) | 12.0.2 | GPL-3.0 | File doppi e immagini simili | 27 | apertura |
| [FluentCleaner](https://github.com/builtbybel/FluentCleaner) | 26.12.26 | MIT | Pulizia a richiesta | 1 | apertura (versione Classic) |
| [RustDesk](https://rustdesk.com/) | 1.5.5 | AGPL-3.0 | Assistenza remota | 26 | apertura |
| [UniGetUI](https://github.com/Devolutions/UniGetUI) | 2027.1.0 | MIT | Interfaccia per winget, npm, pip, cargo | 40 | apertura; nessun avvio automatico |
| [Obsidian](https://obsidian.md/) | 1.16.2 | Gratuito, proprietario | Note Markdown | 239 | apertura |
| [Syncthing](https://syncthing.net/) | 2.2.0 | MPL-2.0 | Sincronizzare cartelle | 14 | attivazione, pannello, spegnimento |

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

## Installate ma non configurate

- **Obsidian**: si apre su "crea o apri una cartella di note".
- **Syncthing**: spento. Si accende da Orbit, *Avvio e servizi*: parte a ogni accesso e apre il pannello su `127.0.0.1`. Occupa circa 58 MB.
- **UniGetUI**: niente avvio automatico, icona residente, statistiche o aggiornamento da sé.
- **RustDesk**: nessun accesso non presidiato finché non lo si attiva nell'app.
- **Veeam Agent, Backrest e restic** non sono nella ISO: si installano da Orbit ([BACKUP.md](BACKUP.md)).

LocalSend e Syncthing ricevono solo su reti private e di dominio. Su una rete pubblica Windows chiede il permesso.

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

**FluentInfo non è incluso.** Esiste solo nel Microsoft Store (9N949BZL5KM2), senza un pacchetto da scaricare e verificare. Le
informazioni su un file multimediale si leggono in Screenbox o LosslessCut.

## Aggiungere o aggiornare un'app

1. Cambiare la voce nel catalogo: versione, `url`, `sha256`, `size`.
2. `scripts/fetch-apps.sh` sull'host scarica e controlla i file in `/root/cachywin-apps`; `scripts/update-publish.sh index` aggiorna l'indice.
3. Provarla sulla VM con `CachyWin-AppStore.ps1 -Setup -From <cartella>`.

Sul PC, le versioni nuove arrivano col catalogo firmato ([UPDATES.md](UPDATES.md)) e si installano da Orbit, *App Store*.
