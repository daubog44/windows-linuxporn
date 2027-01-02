# RAM delle app quando sono aperte (v49)

A riposo queste app occupano **0 MB**: nessuna resta in esecuzione. Qui si parla solo di quanto usano da aperte.

## In breve

- **Nessuna app dell'ISO si ottimizza «come il browser».** I guadagni di Helium vengono dalla cache avanti/indietro, dai processi per sito e dalle schede ferme.
  Un'app Electron ha di solito una finestra e una pagina: quelle leve non ci sono.
- **Nessun flag aggiunto.** I flag generici sono stati misurati su Helium e non risparmiano, oppure fanno morire le pagine pesanti.
- **Conta la configurazione**: niente icona residente, niente avvio automatico (già fatto), pochi plugin in Obsidian.
- **Le app non sono state misurate**: su questo PC non sono installate e la VM era occupata. `scripts/app-ram.ps1` le misura tutte.

## Tabella

«Nota» = letto nei file dell'app o nella configurazione della ISO. RAM: solo valori con una fonte.

| App | Tipo | RAM da aperta | Cosa si può fare | Rischio | Stato |
| --- | --- | --- | --- | --- | --- |
| Helium | Chromium 159 | 8 schede: 960 → 517 MB fino a 8 GB, 760 oltre | flag, estensione | basso | **fatto** ([BROWSER.md](BROWSER.md)) |
| Obsidian 1.16.2 | Electron 45.3.4 | meno di 250 MB secondo un utente del forum; 6-10 GB con 20.000 note, 50.000 immagini e plugin | pochi plugin, vault divisi | nessuno | vault di esempio senza plugin di terzi |
| LosslessCut 3.70.2 | Electron 42.11.15 | da misurare | niente: già a istanza singola, salvo scelta contraria nelle opzioni | - | invariato |
| Upscayl 2.15.0 | Electron 27.3.11 | da misurare; durante l'ingrandimento conta la memoria video | niente: usa già `--in-process-gpu` di suo | - | invariato |
| UniGetUI | WinUI / .NET | da misurare | niente icona residente | nessuno | **già fatto** |
| Filee | desktop | da misurare | `closeAction: Quit`, niente avvio con Windows | nessuno | **già fatto** |
| RustDesk | Rust + Flutter | da misurare | servizio fermo, niente icona | nessuno | **già fatto** |
| LocalSend | Flutter | da misurare | chiuderla dopo l'uso: aperta serve a ricevere | nessuno | invariato |
| FluentWeather, Screenbox, NanaZip | UWP / WinUI | da misurare | Windows le sospende in secondo piano | - | invariato |
| FluentCleaner, FluentInfo, Text Grab, PDFgear | .NET / WinUI | da misurare | niente | - | invariato |
| Zed, WezTerm, RustyFiles, Argus, Oculante, Smooth | nativo (Rust) | Smooth 9 MB; le altre da misurare | niente; in Zed pesano i server dei linguaggi, non l'editor | - | invariato |
| Heronite | app gaming | da misurare | niente | - | invariato |

In Zed: su questo PC `haskell-language-server` da solo occupava 1,8 GB, Zed 168 MB. Chiudere il progetto chiude anche il server.

## Flag per Electron: perché no

`--js-flags` è documentato da Electron. La documentazione però non dice se funziona in un'app già impacchettata, e qui non è stato provato.

| Flag | Verdetto | Perché |
| --- | --- | --- |
| `--js-flags=--max-old-space-size=N` | **no** | è un tetto, non un risparmio. Su Helium: nessun MB in meno e pagina da 300 MB **morta**. In Obsidian vorrebbe dire chiudersi mentre si scrive |
| `--js-flags=--optimize-for-size` | no | su Helium +6/+45 MB, cioè niente |
| `--renderer-process-limit`, `--process-per-site` | no | una sola finestra: niente da unire |
| `BackForwardCacheSize` | no | l'app non naviga fra pagine |
| `--in-process-gpu` | no | circa 35 MB, ma un crash della grafica chiude l'app. Upscayl lo fa già per scelta sua |
| `--disable-gpu`, accelerazione spenta | no | sposta il lavoro sulla CPU, contro «GPU prima di tutto» |

**Eccezione**: se Obsidian scatta su grafica AMD integrata, gli utenti segnalano MPO insieme all'accelerazione hardware. Prima si prova a spegnere MPO da
Orbit. È un rimedio agli scatti, non alla RAM.

Un flag nel solo menu Start varrebbe comunque a metà: `obsidian://` e «Apri con» avviano l'eseguibile direttamente. Per Helium c'è un launcher;
qui non c'è un guadagno che lo giustifichi.

## Obsidian: cosa funziona

1. Tenere pochi plugin della community. È la causa più citata nel [forum](https://forum.obsidian.md/t/im-having-some-insane-memory-usage-memory-leak-in-obsidian/80076):
   quelli che indicizzano (ricerca, database) possono tenere un indice proprio.
2. Con decine di migliaia di file, dividere il vault. È un consiglio degli utenti, [non misurato](https://forum.obsidian.md/t/reducing-the-memory-footprint-of-obsidian/102332).
3. Chiudere la vista grafico dopo l'uso.

## Misurare

```text
scripts\app-ram.ps1                                 tutte le app note installate, 25 secondi l'una
scripts\app-ram.ps1 -Out app-ram.json               salva anche in JSON
scripts\app-ram.ps1 -Exe "...\Obsidian.exe" -Arguments "--js-flags=--optimize-for-size"
```

Somma la memoria privata dell'app e dei processi figli, poi la chiude. Salta le app già aperte. Un flag si adotta solo con tre giri per parte e almeno
30 MB in meno, senza perdere funzioni. Provato solo il meccanismo, con un programma di Windows.

## Fonti

Versioni di Electron, interruttori interni e fuse: letti nei pacchetti dell'ISO. [Switch di Electron](https://www.electronjs.org/docs/latest/api/command-line-switches),
[fuse](https://www.electronjs.org/docs/latest/tutorial/fuses), [limite di 4 GB dell'heap](https://www.electronjs.org/blog/v8-memory-cage),
[Obsidian e MPO](https://forum.obsidian.md/t/stuttering-obsidian-on-amd-igpu-if-enabled-1-windows-multiplane-overlay-mpo-2-hardware-acceleration/98629).
