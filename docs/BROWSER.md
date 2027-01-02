# Browser: Helium, RAM e motore (v48)

## Configurazione v48

Valida sulla build **ufficiale**, senza fork. Le sezioni successive sono la ricerca della v47 su cui si basa; dove dicono «configurazione invariata» o
«niente da aggiungere» vale quello che è scritto qui. La build CachyWin è un canale facoltativo: [HELIUM_BUILD.md](HELIUM_BUILD.md).

| Cosa | Come | Quando |
| --- | --- | --- |
| Cache avanti/indietro di 1 pagina | `--enable-features=BackForwardCacheSize:cache_size/1` | sempre |
| Al massimo 4 processi per le pagine | `--renderer-process-limit=4` | solo con RAM fino a 8 GB |
| Schede ferme scaricate dopo 15 minuti | estensione `cachywin-tab-sleeper` con `--load-extension` | sempre |
| Memory Saver, niente processi in background | policy già presenti | sempre |

### Un solo punto per i flag: `cachywin-helium.exe`

I flag valgono solo per il primo processo di Helium, quindi tutte le strade devono passare dallo stesso programma. È un eseguibile di 141 KB
(`control/cachywin-helium`) che aggiunge i flag, inoltra gli argomenti così come sono ed esce.

| Da dove si apre | Come ci arriva |
| --- | --- |
| Link e file web | ProgID `CachyWin.Helium`, scritto da `CachyWin-FileAssoc.ps1` |
| Menu Start | collegamento riscritto da `CachyWin-Helium.ps1 -Setup` |
| Barra Smooth | il pin usa l'identità (AUMID) di Helium, quindi apre lo stesso collegamento |
| `chrome.exe` da Esegui | App Paths |
| Alt+B | GlazeWM |

- **Gli aggiornamenti di Helium** riscrivono il suo ProgID e il suo collegamento Start, non il nostro ProgID. Il collegamento torna a posto con
  `-Setup`, che gira a ogni passaggio di `CachyWin-FileAssoc.ps1`. Nel frattempo Start e il pin aprono Helium senza flag, i link no.
- `DefaultBrowserSettingEnabled=0` toglie l'invito a diventare predefinito, che rimetterebbe il ProgID di Helium.
- **Limite**: chi avvia direttamente `chrome.exe` dalla cartella di Helium non passa dai flag. Controllo: `helium://version`, oppure Orbit
  `--verify`, voce «Helium avviato con i flag per la memoria».
- Il limite dei processi ha un prezzo: schede dello stesso sito condividono blocchi e crash. Per questo resta sotto gli 8 GB.

### L'estensione `cachywin-tab-sleeper`

Il Memory Saver di Chromium non scende sotto le 2 ore. L'estensione usa `chrome.tabs.discard()` dopo **15 minuti**. Quella funzione salta le protezioni di
Chromium, quindi le ricontrolla lei. Non tocca: la scheda attiva, quelle fissate, con audio, con moduli o testo modificati, con una chiamata o un video in corso,
con le notifiche consentite, e quelle che non riesce a leggere. Per tenere sveglia una scheda basta **fissarla**.

- Si sveglia solo quando scade una scheda e tiene lo stato in memoria. Non invia nulla.
- Il permesso sui siti serve a leggere se un modulo è stato compilato.
- **Perché non con una policy**: su un PC fuori da un dominio Chromium **blocca** `ExtensionInstallForcelist` per le estensioni fuori dallo store. Provato: nessuna
  richiesta è arrivata al nostro server. `--load-extension` funziona e non chiede la modalità sviluppatore.

### Prove della v48

Su runner GitHub `windows-2025` usa e getta, con Helium ufficiale 0.23.4.1 ([ramo `cachy-test`](https://github.com/daubog44/helium-windows/tree/cachy-test)).
Gli script sono `scripts/test-helium.mjs` e `scripts/test-helium-install.ps1`. **Non provato**: la ISO installata, la VM 9002, un uso vero di giorni.

| Prova | Esito |
| --- | --- |
| Link https da Windows, collegamento Start, App Paths | Helium parte con i flag, indirizzo intero |
| Associazioni dell'utente dopo `CachyWin-FileAssoc.ps1` | 3 su 3 su `CachyWin.Helium` |
| Installer di Helium rilanciato | il nostro ProgID resta, Start perde i flag, `-Setup` lo ripara |
| Cache a 1 pagina | la prima «Indietro» arriva dalla cache, le altre no. Senza flag le prime due sì, la terza (prima pagina della scheda) no |
| Estensione, attesa ridotta a mezzo minuto | 6 giri su 6: scaricata solo la scheda ferma. Intatte quelle con testo, con fotocamera, fissata e attiva. Si ricarica quando la si riapre |
| `ExtensionInstallForcelist` da un nostro server | `[BLOCKED]` in `helium://policy`, estensione assente |
| Canali, aggiornamento e ritorno indietro | [HELIUM_BUILD.md](HELIUM_BUILD.md#stato) |

Nei primi giri la prova dell'estensione è fallita più volte, sembrava che perdesse il testo. Era un errore della prova: al primo avvio la pagina a volte
non si collegava al server locale, e questo veniva letto come «scaricata». Ora lo stato si chiede al browser, e la traccia delle decisioni è in `--trace`.
L'attesa vera di 15 minuti non è stata cronometrata.

### Misure della v48

Runner `windows-2025` (4 CPU virtuali, 16 GB, **niente GPU**), stesse pagine della v47. MB privati, mediana (minimo-massimo) di 5 giri; una seconda serie di
5 giri su altre macchine ha dato mediane entro 9 MB. «PC fino a 8 GB» = cache a 1 pagina, limite 4 ed estensione insieme.

**Mentre si naviga** (8 schede leggere, tre siti ciascuna):

| Configurazione | 8 schede | Rispetto alla base | Processi |
| --- | --- | --- | --- |
| Predefinita | 960 (953-974) | - | 34 |
| Cache a 1 pagina | 760 (751-770) | **-200** | 25 |
| PC fino a 8 GB | 517 (510-523) | **-443** | 14 |

**8 schede normali, senza navigare**:

| Configurazione | Pagina vuota | 8 schede | Schede scaricate | Processi |
| --- | --- | --- | --- | --- |
| Predefinita | 270 (267-275) | 607 (597-617) | 348 (344-353) | 18 |
| Limite 4 | 269 (268-277) | 532 (512-539) | 346 (322-349) | 13 |
| Solo estensione | 295 (289-301) | 635 (629-637) | 371 (365-379) | 19 |
| PC fino a 8 GB | 290 (290-294) | 561 (559-570) | 384 (384-390) | 15 |

- **Il guadagno grosso è la cache avanti/indietro**, e arriva a tutti. Su un PC con più di 8 GB, che non ha il limite dei processi, conta la riga da 760.
- **L'estensione costa 20-30 MB mentre è sveglia**, e la tabella la legge così. Chromium ferma le estensioni inattive dopo circa mezzo minuto: il costo a riposo non è
  stato misurato. Conviene se si tengono schede aperte: con otto schede lo scarico ne toglie circa 260 (da 635 a 371).
- «Schede scaricate» è lo scarico chiesto a mano, non quello dell'estensione dopo 15 minuti.
- I valori assoluti non si confrontano con le tabelle della v47: là c'è una GPU vera.

# Ricerca della v47

Ricerca e misure del 29/12/2026 su Helium **0.23.4.1** (Chromium **159.0.8154.112**). I sorgenti Chromium citati sono letti a quel tag; quelli
di Helium dal ramo principale del 25/12/2026.

## In breve

**Aggiornamento, secondo giro di prove** (dettagli in «Secondo giro» e «Toccare il sorgente»):

- **«Mezzo giga in idle» non è il valore a regime.** I 352 MB della pagina vuota erano letti 3 secondi dopo l'avvio, con uBlock ancora in
  caricamento. Dopo 40 secondi sono **circa 250 MB**.
- **La voce più pesante che nessuno aveva misurato è la cache avanti/indietro**: otto schede che visitano tre pagine ciascuna occupano **970 MB**,
  509 senza cache e **766 con una sola pagina in cache**. È memoria temporanea (10 minuti al massimo) e Chromium la libera se la RAM scarseggia.
- **Nessuna policy per Windows regola queste cose**, quindi la configurazione di CachyWin resta invariata. Servono patch: tre sono pronte in
  `docs/helium-patches/`, verificate solo come applicabili, **non compilate**.
- **`--in-process-gpu` no**: toglie circa 35 MB, ma un crash della grafica chiude tutto il browser (provato).

Dal primo giro:

- **Nessun flag aggiunto.** Provati uno per uno, stanno quasi tutti nel rumore di misura. I due che fanno risparmiare qualcosa hanno un
  prezzo che non vale la pena (sotto).
- **Quello che conta è scaricare le schede in secondo piano**: 180-217 MB in meno su circa 650 nel nostro test. CachyWin lo fa già al
  livello massimo (`MemorySaverModeSavings=2`), cioè dopo **2 ore** di inattività.
- **Helium è già ottimizzato in partenza**: Memory Saver, congelamento delle schede e niente precaricamento sono predefiniti nel suo codice.
- **Sostituire V8 o Blink dentro Helium non è fattibile** per noi: sarebbe un altro browser. **Slimium** riduce il codice, non misura la RAM.
- A browser chiuso Helium non occupa RAM (`BackgroundModeEnabled=0`): non incide sull'obiettivo «meno di 1 GB a riposo».

## Cosa fa già Helium

| Comportamento | Dove | Effetto |
| --- | --- | --- |
| Memory Saver attivo | patch `memory-saving-by-default` | Chromium lo tiene spento |
| Congelamento delle schede in eccesso | patch `infinite-tab-freezing` | attivo (in Chromium è spento) |
| Precaricamento e predittore spenti | patch `disable-page-preloading` | ignora la preferenza salvata: `NetworkPredictionOptions` è superfluo |
| Interfacce WebUI non precaricate | patch `disable-top-chrome-webui-preload` | un processo in meno pronto a vuoto |
| Schede ripristinate caricate solo all'attivazione | patch `lazy-session-restore` | codice presente; quando si applichi non è stato provato |
| Build | `flags.gn`, `flags.windows.gn` | `is_official_build`, profilo PGO proprio, niente SwiftShader, Safe Browsing, mDNS, Reporting, Remoting |

`docs/flags.md` non esiste più nel repository di Helium: le fonti sono `flags.gn` e la cartella `patches/`.

## Policy esaminate

Helium legge `HKLM\SOFTWARE\Policies\Helium` (patch `change-branding`). Tutti i nomi qui sotto sono presenti in `chrome.dll`, tranne dove indicato.

| Policy | Decisione | Motivo |
| --- | --- | --- |
| `HighEfficiencyModeEnabled=1` | **già attiva** | Memory Saver non si può spegnere per sbaglio |
| `MemorySaverModeSavings=2` | **già attiva** | scarica dopo 2 ore invece di 4 (medio) o 6 (moderato) |
| `BackgroundModeEnabled=0` | **già attiva** | nessun processo dopo la chiusura |
| `TotalMemoryLimitMb` | da provare in VM | oltre la soglia (minimo 1024) segnala pressione di memoria critica e scarica schede. Un valore fisso penalizza i PC con molta RAM e il conto somma il resident set di ogni processo |
| `EnableMediaRouter=0` | no | nessun risparmio misurato, si perde Cast |
| `NetworkPredictionOptions=2` | no | Helium lo impone già nel codice |
| `HardwareAccelerationModeEnabled=0` | **no** | risparmia RAM ma sposta grafica e video sulla CPU |
| `SitePerProcess`, `IsolateOrigins` | no | servono ad aumentare l'isolamento, non a ridurre la RAM |
| `IntensiveWakeUpThrottlingEnabled`, `BatterySaverModeAvailability` | no | riguardano CPU e batteria |
| `MetricsReportingEnabled` | no | non è una leva per la RAM |
| `RendererProcessLimit` | **non è una policy** | esiste solo lo switch `--renderer-process-limit` |

`MemorySaverModeSavings=2` ha un costo: tornando su una scheda ferma da più di 2 ore, la pagina si ricarica. Chromium protegge fra l'altro
le schede attive, fissate, con audio recente o con moduli modificati.

### Come si passano i flag su Windows

- Gli switch valgono solo per il **primo** processo: se Helium è già aperto, il nuovo avvio passa la richiesta a quello esistente.
- I link arrivano dall'associazione `chrome.exe --single-argument %1`, la barra Smooth avvia `chrome.exe` senza argomenti. Un flag nel solo
  collegamento del menu Start varrebbe quindi a volte sì e a volte no.
- `helium://flags` salva in `Local State` (`browser.enabled_labs_experiments`) e copre solo le voci di quella pagina.
- `chrome++.ini` appartiene a un progetto di terzi che inietta una DLL: escluso.

Per questo la v47 non aggiungeva flag. La v48 li applica con `cachywin-helium.exe`, da cui passano tutte le strade (vedi «Configurazione v48»).

## Misure

### Metodo

`scripts/bench-helium-ram.mjs`, su HP 255 G8 (Ryzen 5 5500U, 8 GB) con Windows 11 LTSC 2024:

- profilo temporaneo, mai quello dell'utente; si contano solo i processi avviati dal test;
- otto schede nella stessa finestra su sei siti locali diversi, ognuna con 1500 righe, 60.000 oggetti JavaScript, un canvas e un iframe di
  un altro sito;
- GC di V8 forzato prima di leggere; tre giri alternati; almeno 1300 MB liberi; scartati i giri in cui una pagina non risponde;
- valore confrontato: **memoria privata** totale dei processi, che non cala se Windows va in paging.

Tre errori corretti prima dei numeri finali, utili a chi rifà il test:

1. al **primo avvio** uBlock Origin (integrato) compila le liste e sale a **465 MB** per 20-30 secondi, poi scende a **82 MB**. Serve un
   profilo assestato, lasciato aperto **3 minuti**: con 60 secondi le misure risultavano circa 100 MB più alte;
2. senza GC forzato e con quel disturbo la stessa configurazione oscillava fra 838 e 1323 MB;
3. le schede create dal protocollo di debug finiscono in finestre separate, quindi visibili e non scaricabili, se non si chiede `background`.

### Risultati

Helium con una sola pagina vuota, **3 secondi dopo l'avvio**: **311-358 MB** privati (mediana 352; a regime circa 250, vedi «Secondo giro»), di cui circa 110 il processo GPU e 110 uBlock Origin appena caricato.

| Configurazione | 8 schede, MB privati (3 giri) | Mediana | Differenza giro per giro | Processi |
| --- | --- | --- | --- | --- |
| **Predefinita** | 637 / 645 / 694 | 645 | - | 18 |
| **Schede in secondo piano scaricate** | 457 / 428 / 507 | 457 | **-180 / -217 / -187** | 11 |
| `--disable-gpu` | 560 / 557 / 601 | 560 | -77 / -88 / -93 | 18 |
| `--renderer-process-limit=4` | 605 / 569 / 602 | 602 | -32 / -76 / -92 | 13 |
| `--process-per-site` | 606 / 620 / 648 | 620 | -31 / -25 / -46 | 15 |
| `--disable-site-isolation-trials` | 663 / 653 / 651 | 653 | +26 / +8 / -43 | 15 |
| senza processo di riserva (`SpareRendererForSitePerProcess`) | 648 / scartato / 669 | - | +11 / - / -25 | 16-17 |
| `--media-router=0` | 650 / 693 / 685 | 685 | +13 / +48 / -9 | 18 |
| `--js-flags=--optimize-for-size` | 682 / 688 / 700 | 688 | +45 / +43 / +6 | 18 |

La riga «scaricate» comprende la scheda `chrome://discards` usata per chiedere lo scarico (circa 45 MB in una prova a parte): il guadagno vero
è un po' maggiore. La configurazione predefinita varia da sola di 57 MB: differenze più piccole non dimostrano nulla.
Una prova separata, con un profilo di prova creato da zero, ha dato 679 MB con otto schede e 502 dopo lo scarico (-177).

**Limiti.** Pagine sintetiche e offline, un solo PC, tre giri. I siti veri pesano di più. Le policy non sono state provate
una per una sul PC (scriverle richiede l'amministratore e avrebbero effetto sull'Helium in uso): lo scarico è stato richiesto a mano,
senza aspettare le 2 ore.

### Perché i due flag che risparmiano restano fuori

- **`--disable-gpu`**: video, WebGL e scorrimento passano alla CPU, contro la scelta «GPU prima di tutto».
- **`--renderer-process-limit=4`**: 30-90 MB in meno con otto schede, ma più schede dello stesso sito nello stesso processo: se una si
  blocca o va in crash, trascina le altre. In più non c'è un modo affidabile di applicarlo. Chromium calcola già il limite dalla RAM
  (metà della RAM divisa per 85 MB, massimo 82) e raggruppa due schede dello stesso sito.
- **`--disable-site-isolation-trials`** non risparmia in modo misurabile e toglie una difesa fra siti: da non usare.

## Secondo giro: flag non ancora provati

Stesso PC, stesso metodo, stesso Helium 0.23.4.1. Valori in MB privati: mediana (minimo-massimo) di tre giri (quattro per la pagina vuota di base e GPU). In ogni tabella la base è rimisurata
insieme alle varianti: si confronta solo dentro la stessa tabella.

### Pagina vuota: quanto pesa davvero

| Configurazione | 3 s dopo l'avvio | dopo 40 s |
| --- | --- | --- |
| **Predefinita** | 322 (313-327) | 252 (247-256) |
| `--in-process-gpu` | 286 (281-288) | 219 (216-224) |
| rete nel processo principale | 309 (305-314) | 243 (242-249) |
| Predefinita, senza la lista `urlhaus-1` di uBlock | 269 (264-272) | 224 (224-226) |

Composizione della base dopo 40 secondi: processo principale 40, GPU 82-88, tre renderer 100-106 (uBlock, la pagina e quello di riserva), due
processi di servizio 20, gestore dei crash 2.

### Otto schede, pagine normali

Stesse pagine del primo giro (la base torna: 645 allora).

| Configurazione | Pagina vuota | 8 schede | Scaricate | Processi |
| --- | --- | --- | --- | --- |
| **Predefinita** | 325 (313-349) | 651 (651-659) | 428 (427-441) | 18 |
| `--in-process-gpu` | 291 (287-316) | 618 (612-621) | 396 (396-403) | 17 |
| `--renderer-process-limit=2` | 308 (291-317) | 585 (576-591) | 451 (442-466) | 14 |
| i due insieme | 303 (266-310) | 553 (548-561) | 418 (416-422) | 12 |

### Otto schede, pagine leggere

Stessi siti e stessi processi, ma con un decimo degli oggetti JavaScript e 300 righe invece di 1500 (`--light`). Serve quando il PC non ha 1300 MB liberi.

| Configurazione | Pagina vuota | 8 schede | Scaricate | Processi |
| --- | --- | --- | --- | --- |
| **Predefinita** | 323 (320-327) | 568 (567-569) | 436 (435-437) | 18 |
| `--in-process-gpu` | 287 (281-288) | 541 (536-555) | 406 (404-410) | 17 |
| `--renderer-process-limit=2` | 300 (294-306) | 494 (491-500) | 428 (423-434) | 13 |
| `--renderer-process-limit=1` | 302 (299-302) | 490 (486-494) | 428 (421-429) | 13 |
| `--in-process-gpu` e limite 2 | 270 (267-274) | 465 (463-470) | 397 (395-399) | 12 |
| `--enable-low-end-device-mode` | 301 (296-304) | 549 (547-554) | 409 (374-412) | 16 |
| rete nel processo principale (`NetworkServiceInProcess2`) | 307 (305-317) | 558 (550-563) | 423 (423-429) | 16 |

Seconda serie, con la propria base:

| Configurazione | Pagina vuota | 8 schede | Scaricate | Processi |
| --- | --- | --- | --- | --- |
| **Predefinita** | 321 (314-325) | 570 (557-575) | 433 (426-446) | 17 |
| `--max-old-space-size=128` | 316 (313-323) | 566 (556-569) | 435 (428-437) | 18 |
| `--max-old-space-size=256` | 325 (320-328) | 578 (574-580) | 440 (439-444) | 18 |
| `--disable-gpu-compositing` | 248 (239-252) | 496 (493-508) | 329 (323-331) | 17 |

Terza serie, con 20 secondi di attesa perché le schede si congelino:

| Configurazione | Pagina vuota | 8 schede | Scaricate | Processi |
| --- | --- | --- | --- | --- |
| **Predefinita** | 327 (317-327) | 529 (489-539) | 394 (392-398) | 17 |
| `MemoryPurgeOnFreeze` | 320 (318-325) | 539 (536-539) | 394 (390-397) | 17 |

### Cache avanti/indietro

Otto schede leggere, ognuna passa per tre siti (`--light --nav`). Alla fine il test torna indietro in una scheda e controlla che la pagina arrivi
davvero dalla cache: è successo in tutti i giri con la cache attiva e in nessuno con la cache spenta.

| Configurazione | 8 schede dopo la navigazione | Processi |
| --- | --- | --- |
| **Predefinita** (6 pagine per scheda) | 970 (963-1010) | 34 |
| `BackForwardCacheSize:cache_size/1` | 766 (763-769) | 26 |
| `--disable-features=BackForwardCache` | 509 (496-566) | 17 |

La combinazione `--in-process-gpu --renderer-process-limit=2 --disable-features=BackForwardCache` è stata provata solo in una serie precedente, con meno RAM libera:
472 MB (433-473), contro 515 (506-531) della sola cache spenta. Vale lo stesso no di `--in-process-gpu`.

La base di quella serie, con circa 1100 MB liberi, è stata scartata: la controprova falliva perché Chromium aveva già svuotato la cache da solo. Sui PC in affanno
il guadagno quindi è minore. Il dato viene da pagine nuove di siti diversi: sui siti veri molte pagine non sono ammesse alla cache.

### Prove di tenuta

Una pagina che alloca 300 MB nell'heap di V8, poi un crash del processo grafico provocato dal protocollo di debug (`--stress`).

| Configurazione | Pagina da 300 MB | Dopo il crash della grafica |
| --- | --- | --- |
| Predefinita | funziona | il browser resta aperto, l'altra scheda risponde |
| `--in-process-gpu` | non provata con lo script corretto | **si chiude tutto il browser** (2 prove su 2) |
| `--max-old-space-size=256` | **la scheda muore** | il browser resta aperto |
| `--max-old-space-size=128` | **la scheda muore** | il browser resta aperto |

### Verdetto per flag

| Flag | Verdetto | Perché |
| --- | --- | --- |
| `--in-process-gpu` | **no** | circa 35 MB in meno (la memoria della GPU si sposta nel processo principale), ma ogni crash del driver chiude il browser. Si perde anche la sandbox del processo GPU |
| `--renderer-process-limit=1` o `=2` | **no come flag, sì come patch** | 65-80 MB in meno. I due valori sono equivalenti: con l'isolamento dei siti ogni sito tiene comunque il suo processo, quindi il limite unisce solo le schede dello stesso sito. Il prezzo è che un blocco le coinvolge tutte |
| `--enable-low-end-device-mode` | no | circa 20 MB. Finge 512 MB di RAM: è pensato per Android e per i test e può cambiare altri comportamenti |
| `--disable-features=BackForwardCache` | **no, meglio ridurla** | risparmio più alto di tutti navigando, ma «Indietro» ricarica sempre la pagina |
| `BackForwardCacheSize:cache_size/1` | **sì, come patch** | circa 200 MB in meno navigando; l'ultima pagina resta istantanea |
| `--max-old-space-size=128` o `256` | **no** | nessun risparmio misurabile e le pagine pesanti muoiono |
| rete nel processo principale | no | circa 10 MB; un crash della rete chiude il browser |
| `--disable-gpu-compositing` | **no** | 75 MB in meno, ma la composizione passa alla CPU: contro «GPU prima di tutto» |
| `MemoryPurgeOnFreeze` | non dimostrato | nessuna differenza nel nostro test. La [proposta per Helium](https://github.com/imputnet/helium/pull/2750) dichiarava il 2-4% ed è stata chiusa senza essere accettata |
| `TotalMemoryLimitMb` | da provare in VM | il codice la applica solo se arriva da una **policy** (`pref->IsManaged()`): scriverla nel profilo di prova non ha effetto, serve l'amministratore |

Restano validi i limiti dei flag su Windows descritti sopra: contano solo per il primo processo, e i link non li passano. Per questo nessuno è stato
messo nei collegamenti di CachyWin.

## Toccare il sorgente: patch proposte per Helium

Le patch stanno in `docs/helium-patches/`, nel formato della cartella `patches/` di Helium. **Stato: si applicano a Chromium 159.0.8154.112, anche dopo
`infinite-tab-freezing`, che modifica uno degli stessi file. Non sono state compilate né provate in un browser.** I risparmi indicati vengono dai flag equivalenti o dallo scarico manuale.

### 1. Scaricare le schede dopo 15 minuti: `memory-saver-fast-discard.patch`

- **Dove**: `chrome/browser/performance_manager/policies/memory_saver_mode_policy.cc`, funzione `GetTimeBeforeDiscardForCurrentMode()`. I tempi sono **fissi
  nel codice**: 6, 4 e 2 ore. La preferenza `time_before_discard_in_minutes` esiste ancora, ma questa funzione non la legge: cambiarla non serve.
- **Cosa fa**: al livello massimo usa 15 minuti, regolabili con il nuovo parametro `MemorySaverFastDiscard:time_before_discard`.

```diff
     case MemorySaverModeAggressiveness::kAggressive:
+      if (base::FeatureList::IsEnabled(features::kMemorySaverFastDiscard)) {
+        return features::kMemorySaverFastDiscard_TimeBeforeDiscard.Get();
+      }
       return base::Hours(2);
```

- **Effetto atteso**: lo stesso scarico misurato sopra, dopo 15 minuti invece di 2 ore.
- **Protezioni che restano**: scheda attiva o visibile, fissata, con audio (e per un minuto dopo), picture-in-picture, PDF, moduli o testo modificati,
  microfono, camera o schermo condivisi, USB e Bluetooth, DevTools aperti, permesso di notifica, titolo o icona aggiornati in secondo piano, siti esclusi
  dall'utente.
- **Rischi**: ricariche più frequenti, con dati di rete e possibile perdita dello stato delle applicazioni web che non lo salvano. Una scheda visitata più di
  15 volte non viene mai scaricata, e una protetta allo scadere del tempo non viene ricontrollata finché non la si riapre: vale già oggi.
- **Perché non 5 minuti**: è il tempo di una pausa breve, e le ricariche si noterebbero.

### 2. Cache avanti/indietro più piccola: `back-forward-cache-size.patch`

- **Dove**: `content/browser/back_forward_cache/back_forward_cache_impl.cc`, `kBackForwardCacheSizeCacheSize`: da 6 a **1** pagina per scheda.
- **Effetto misurato** con il flag equivalente: 970 → 766 MB con otto schede appena usate.
- **Rischio**: basso. Tornando indietro di due o più pagine, la pagina si ricarica.
- La policy `BackForwardCacheEnabled` esiste solo per Android: su Windows non c'è una strada senza patch.

### 3. Meno processi sui PC con 8 GB o meno: `renderer-limit-low-ram.patch`

- **Dove**: `content/browser/renderer_host/render_process_host_impl.cc`, `GetMaxRendererProcessCount()`. Oggi il limite è metà della RAM divisa per 85 MB:
  circa 45 processi con 8 GB, quindi non scatta mai. La patch lo porta a 4 fino a 8 GB di RAM.
- **Effetto misurato** con i flag: 32-92 MB in meno con limite 4 (primo giro), 65-80 con limite 2.
- **Rischio**: medio. Le schede dello stesso sito condividono blocchi e crash. L'isolamento fra siti diversi non cambia.

### Cosa non patchare

- **GPU nel processo principale**: per i motivi visti sopra. Chromium stesso prevede che il processo GPU possa cadere e riparte in modalità più
  sicura; dentro il browser questa rete di protezione non c'è.
- **Processi di servizio**: due in tutto, circa 20 MB. Quello di rete rende circa 10 MB; il gestore dei crash ne usa 2.
- **Processo di riserva**: nel primo giro non dava un risparmio dimostrabile.

### uBlock Origin: perché pesa all'avvio

- **Primo avvio in assoluto**: scarica e compila 19 liste predefinite più quella dell'utente, da cui il picco di 465 MB. Il risultato viene salvato
  («selfie») circa un minuto dopo (`selfieDelayInSeconds: 53`) e riusato agli avvii successivi. Se si chiude Helium prima, al prossimo avvio si ricompila.
- **Avvii successivi**: legge il salvataggio e poi libera la memoria usata per caricarlo. Da qui la discesa da circa 320 a 250 MB in 40 secondi.
- **Metà dei filtri viene da una sola lista**: senza `urlhaus-1` (siti che distribuiscono malware) i filtri passano da 291.287 a 138.458 e Helium
  occupa **circa 50 MB in meno all'avvio e 27 a regime**.
- **Perché non la togliamo**: Helium è compilato senza Safe Browsing (`safe_browsing_mode=0`), quindi quella lista è la protezione contro i siti di malware. Chi
  vuole può spegnerla dal pannello di uBlock. Imporlo con una policy riscriverebbe a ogni avvio anche le scelte dell'utente.
- **Correzione già in arrivo**: la [modifica 3296](https://github.com/imputnet/helium/pull/3296), accolta il 25/12/2026, evita di rileggere tutto l'archivio di uBlock
  a ogni avvio. Gli autori dichiarano processo principale da 166 a 107 MB e uBlock pronto in 202 ms invece di 792. È **successiva alla 0.23.4.1** del 18/12. Nel nostro
  profilo il processo principale parte già da circa 50 MB, quindi il guadagno qui potrebbe essere molto minore: da rimisurare.

### Argomenti GN

Nessuno riduce la RAM senza togliere funzioni. Compressione dei puntatori, sandbox di V8, build ufficiale, PGO e niente SwiftShader ci sono già. Spegnere
la sandbox di V8 toglierebbe una difesa e da solo non è un risparmio dimostrato. Per il resto vale la tabella in «Slimium».

## Quanto si può scendere

| Situazione | Oggi | Con le tre patch (stima) |
| --- | --- | --- |
| Pagina vuota, a regime | circa 250 MB | circa 250: le patch non la toccano |
| 8 schede ferme da 15 minuti | circa 650 MB, fino a 2 ore | circa 440, come lo scarico misurato |
| 8 schede leggere durante la navigazione | circa 970 MB | circa 700-770 |

Sotto i 200-220 MB a pagina vuota non si arriva senza rinunciare alla sicurezza della grafica o a uBlock.

**Subito, senza build**: niente da aggiungere. Tenere Helium aggiornato (modifica 3296), chiudere o ibernare le schede dal menu contestuale.

**Con le patch**, in ordine di convenienza: cache avanti/indietro, scarico a 15 minuti, limite dei processi. La strada consigliata è **proporle a Helium**, non mantenere un
fork: i costi sono quelli in «Quanto costa una build propria», e le tre patch vanno riverificate a ogni versione di Chromium. Attenzione alle loro
regole: serve prima una segnalazione approvata, e chi propone deve dichiarare di non aver fatto scrivere all'IA la maggior parte di una modifica non banale. Queste
patch sono state scritte da un'IA: vanno usate come traccia, non inviate così. Una richiesta di limite di RAM regolabile
([3140](https://github.com/imputnet/helium/issues/3140)) risulta chiusa.

**Non vale la pena**: cambiare motore, Slimium per la RAM, V8 Lite, limiti all'heap, GPU nel processo principale.

## Slimium

*Slimium: Debloating the Chromium Browser with Feature Subsetting*, Qian, Koo, Oh, Kim, Lee, ACM CCS 2020.

**Come funziona.** Divide Chromium in 164 funzioni e le collega al codice con analisi statica, dinamica ed euristica (somiglianza dei nomi e
chiamate). Poi visita i siti scelti, registra il codice usato e sovrascrive il resto **nel binario** con istruzioni illegali.

**Numeri del paper** (Chromium 77, Linux a 64 bit, solo ELF):

- circa 110 MB di codice totale; 41,1 MB collegati a funzioni nella mappa iniziale, 44,9 dopo l'espansione;
- in media **23,85 MB** rimossi (53,1% del codice delle funzioni, 21,7% del totale) e 94 CVE su 153 evitate (61,4%);
- con tutti i 40 siti di prova insieme: 17,4 MB e 73 CVE;
- circa 40 ore di lavoro manuale di un esperto per la mappa iniziale.

**RAM: il paper non la misura.** Riporta dimensione del codice e CVE. Il codice di `chrome.dll` è mappato da file e condiviso fra i processi,
mentre le nostre misure riguardano la memoria privata (heap di V8 e Blink, grafica). È un lavoro sulla **superficie d'attacco**. Se un sito usa
una funzione rimossa, la pagina va in errore: adatto a un chiosco con pochi siti, non a un browser generico. Lo strumento non supporta
Windows (PE) e la mappa va rifatta quando Chromium cambia.

### Cosa si può replicare con gli argomenti GN

| Argomento | Effetto | Verdetto |
| --- | --- | --- |
| `is_official_build`, PGO, `enable_swiftshader=false` | già in Helium | - |
| `dcheck_always_on=false` | già così nelle build ufficiali | - |
| `symbol_level=0` | simboli più piccoli, build più leggera | nessun effetto sulla RAM |
| `enable_pdf=false` | toglie PDFium e l'anteprima di stampa | **perde** i PDF nel browser e l'anteprima di stampa |
| `enable_widevine=false` | toglie il DRM | **perde** i servizi video protetti |
| `v8_enable_lite_mode=true` | niente JIT né WebAssembly | **no**: siti molto più lenti o rotti |
| `use_blink=false` | esiste per iOS | non dà un browser per Windows |
| WebRTC | nessun argomento trovato in `features.gni` | richiederebbe patch; **perde** le videochiamate |
| WebGPU, traduzione | patch o flag a runtime | guadagno in RAM non misurato |
| NaCl, WebSQL | non risultano più nelle dipendenze e negli argomenti letti | niente da togliere |

I dati del team V8 spiegano perché la modalità Lite non conviene: heap medio -22% rispetto a V8 7.1, ma gran parte di quel lavoro è già nel V8 normale
(-18%). Senza JIT, Speedometer 2.0 è circa il 40% più lento e l'heap cala solo dell'1,7%. La compressione dei puntatori (heap fino a -43%,
renderer fino a -20%) è già predefinita su x64 e ARM64.

### Quanto costa una build propria

- **Requisiti ufficiali Chromium**: 100 GB liberi e 8 GB di RAM come minimo, oltre 16 consigliati; per build veloci indica 20 o più core e 64 GB.
- **Riferimento reale**: l'ultima build x64 pubblicata da Helium (18/12/2026) ha richiesto **57 minuti** su un runner Depot `windows-2025-64`.
- **Il nostro Proxmox non è adatto**: i7-8565U (4 core, 8 thread), 15 GB di RAM senza swap e **25 GB liberi**. La compilazione incrociata da Linux è
  supportata da Chromium, ma mancano disco e memoria. Un tempo di build su quella macchina non è stato misurato. Serve un PC o un server a noleggio
  con almeno 16 core, 64 GB di RAM e 200 GB di SSD (stima nostra).
- **Costo continuo**: ogni aggiornamento di sicurezza va ricompilato e distribuito da noi. Si perdono la firma di Helium, il suo canale di
  aggiornamento e la firma VMP di Widevine, che nella loro build usa credenziali proprie.

## Cambiare motore: V8 e Blink

**Dentro Helium no, non senza riscrivere gran parte del browser.**

**V8** non è un componente intercambiabile:

- Blink dichiara le API web in quasi 2.000 file IDL (circa 5.000 attributi e 3.000 operazioni, dato di inizio 2022), da cui si genera codice C++ scritto per V8;
- il DOM vive in **Oilpan**, il garbage collector ospitato *dentro* V8 dalla versione 9.4: oggetti JavaScript e C++ formano un unico heap. Un altro motore
  dovrebbe sostituire anche la gestione della memoria di Blink;
- da V8 dipendono anche estensioni, DevTools, WebAssembly, snapshot di avvio e sandbox di V8.

JavaScriptCore e SpiderMonkey sono motori completi, ma hanno API e GC diversi. QuickJS e Hermes sono nati per l'integrazione in app e dispositivi:
consumano poco, ma non sono pensati per reggere il web a queste prestazioni. Il precedente più vicino va nella direzione opposta: Microsoft,
che aveva un proprio motore (Chakra), passando a Chromium ha adottato V8.

**Blink** è ancora più centrale: layout, stile, pittura, compositor (`cc`), processi, Mojo, accessibilità, DevTools ed estensioni sono costruiti attorno. Toglierlo significa
tenere la cornice della finestra e rifare il resto.

### Ricerca 2026: motori a confronto

Ricerca del 30/12/2026 (fonti in fondo). Nessuno di questi motori si innesta in Helium al posto di V8 o Blink: la tabella serve a capire
cosa esiste e quanto e' maturo.

**Motori JavaScript** (punteggi Octane del javascript-zoo, build amd64 marzo 2026, piu' alto e' meglio; non sono confrontabili con
Speedometer ne' con prove reali):

| Motore | Linguaggio | JIT | Binario | Richards | DeltaBlue | EarleyBoyer | RayTrace | Stato | Chi lo usa |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| V8 14.7 | C++ | a 3 livelli | 21,9 MB | 37.102 | 106.675 | 85.422 | 119.952 | maturo | Chrome, Chromium, Helium, Electron, Node |
| JavaScriptCore | C++ | a 3 livelli | 30,1 MB | 41.148 | 58.977 | 73.810 | 123.356 | maturo | Safari, WebKit, Bun |
| SpiderMonkey 148 | C++/Rust | a 2 livelli | 17,2 MB | 14.025 | 13.640 | 41.172 | 31.376 | maturo | Firefox, Servo |
| Hermes | C++ | nessuno | 4,7 MB | 1.132 | 1.051 | 3.019 | 1.624 | stabile per app | React Native |
| QuickJS / QuickJS-NG | C | nessuno | 1,1 MB | 787 | 722 | 1.688 | 1.316 | stabile per incorporare | piccole app, strumenti |
| LibJS (Ladybird) | C++/Rust | JIT in Rust da ott. 2026 | 47,3 MB | 591 | 539 | 1.379 | 1.004 | alpha | Ladybird |
| Boa 0.22 | Rust | nessuno | 31,9 MB | 170 | 146 | 331 | 297 | sperimentale | incorporare JS in Rust |
| Kiesel 0.4.1 | Zig | nessuno | 14,3 MB | 144 | 140 | 324 | 261 | primo sviluppo | incorporare JS |
| Nova 0.3.1 | Rust | nessuno | 10,3 MB | 52 | 66 | 127 | 164 | sperimentale | ricerca |
| Porffor alpha-32 | JS -> C | compilatore AOT | - | 711 (solo Richards) | - | - | - | alpha | esperimenti |

- **Hermes**: WebAssembly e' un'anteprima dal febbraio 2026, dichiarata non pronta per la produzione; mancano SIMD e thread.
  **QuickJS**: interprete minuscolo, ottimo per script incorporati, non per pagine web moderne.
- **Boa**: il README dichiara piu' del 90% delle specifiche (senza data) e chiama il progetto sperimentale. **Nova**: "non e' veloce",
  RegExp non conforme, niente WebAssembly. **Kiesel**: "sviluppo a uno stadio iniziale". **Porffor**: compila JavaScript in C
  (96,51% di test262 dichiarato dall'autore il 27/12/2026), non e' un motore da browser.
- **LibJS**: il JIT ottimizzante, da ottobre 2026, e' per Linux e macOS (x86-64 e AArch64), non per Windows.

**Motori di rendering e browser**:

| Motore | Browser | Stato a dicembre 2026 | Windows |
| --- | --- | --- | --- |
| Blink | Chrome, Chromium, Helium | maturo | si |
| Gecko | Firefox | maturo | si |
| WebKit | Safari | maturo | port Windows attivo ma senza browser completo: niente WebRTC ne' MediaStream, sandbox non pronta |
| Servo | nightly | **prototipo**: 0.9.0 dell'11/12/2026, Speedometer 3.1 da 7,66 a 11,84 e memoria media da 2.833 a 1.063 MB nello stesso confronto; Google Docs solo con funzioni sperimentali; "non accedete al conto in banca" | nightly x86_64 |
| LibWeb (Ladybird) | Ladybird | **alpha dal 23/11/2026**, solo macOS e Linux; Windows previsto piu' avanti, per ora la CI compila solo il motore JS | non ancora |

- **Ladybird** a fine novembre 2026 dichiara 2.204.810 sotto-test WPT superati, contro 2.249.975 di Chrome, 2.199.091 di Firefox e
  2.181.927 di Safari; circa 10.000 utenti al giorno stimati; Speedometer 3 a 12,6 su Linux; il progetto avverte che alcuni siti non
  vanno, che puo' crashare e che non promette nulla sulla sicurezza.
- **WebKit su Windows** (aggiornamento del 06/11/2025): JIT di JavaScriptCore attivi, ma niente WebRTC e `requestAnimationFrame`
  lontano dai 60 fps; lo usa solo Playwright.
- **Firefox** e' l'unico browser alternativo maturo su Windows. Una prova su MacBook Pro M1 (16 GB, novembre 2026) lo da' a
  1,16 GB con 1 scheda, 2,56 GB con 10, 3,92 GB con 25 e 4,78 GB con 50, contro 1,97 / 4,31 / 7,96 / 9,20 GB di Chrome;
  **su Windows non e' stato misurato** e non e' installato nell'ISO. Firefox scarica da solo le schede quando la memoria e' bassa
  (`browser.tabs.unloadOnLowMemory`).

**Cosa vuol dire per Helium**: non si cambia motore. V8 e' legato a Blink (Oilpan, IDL, DevTools, sandbox, WebAssembly) e Blink
tiene insieme layout, compositor, processi e Mojo; sostituirli e' riscrivere il browser. Restano due strade: (a) cambiare browser
(Firefox, l'unica pronta, con RAM su Windows da misurare e una sola app per categoria come regola); (b) lavorare su V8/Blink come fa
Helium con le patch della v48 o Slimium con gli argomenti GN. Per la v49 si resta su Helium ufficiale aggiornato da solo.

### Alternative reali: cambiare browser
| Motore | Stato a dicembre 2026 | Per CachyWin |
| --- | --- | --- |
| Gecko (Firefox) | maturo su Windows; GeckoView, la versione da integrare, è per Android | unica alternativa completa. **RAM non misurata**: nessuna promessa che usi meno |
| WebKit | il port Windows è mantenuto (cairo, libcurl, solo 64 bit) | è un motore, non un browser pronto con estensioni |
| Servo | versioni 0.x, in rapido sviluppo | non per l'uso quotidiano |
| Ladybird | alpha dal 23/11/2026, solo macOS e Linux; il progetto avvisa che alcuni siti non vanno e non promette sicurezza | non esiste per Windows |

**Verdetto:** la sostituzione del motore è un progetto di ricerca di anni, fuori da v47 e v48. Helium resta il browser di CachyWin.

## Decisione per la v47

- `CachyWin-AppConfig.ps1`: **invariato**. Le tre policy presenti sono quelle giuste e nessun'altra ha un beneficio dimostrato.
- `helium-initial_preferences.json`: **invariato**. Provato su una copia di Helium 0.23.4.1 con profilo nuovo: tutte le **13 preferenze** vengono applicate.
- Nessun collegamento o associazione modificati. Nessuna nuova voce in Orbit, perché non ci sono nuove policy.
- Nuovo `scripts/bench-helium-ram.mjs`, per ripetere le misure a ogni aggiornamento di Helium. Non va nella ISO.

## Piano

**v47, in VM (da fare):**

- [ ] con le policy applicate, `helium://policy` mostra le tre voci senza errori;
- [ ] provare `TotalMemoryLimitMb` a metà della RAM fisica (minimo 2048) su VM da 4 e 8 GB: schede ricaricate, CPU a riposo, video in secondo piano. Da
      adottare solo se aiuta sui PC con poca RAM senza ricariche fastidiose. In quel caso aggiungere anche il controllo in Orbit e nell'E2E;
- [ ] misurare il primo avvio: il picco di uBlock (465 MB) coincide con il primo uso di un PC da 4 GB.

**v48, solo se conviene:**

- [ ] rimisurare con la prima versione di Helium che contiene la modifica 3296;
- [ ] segnalare a Helium la misura sulla cache avanti/indietro e il tempo di scarico fisso, prima di proporre codice;
- [ ] se si trova una macchina adatta, una build con le tre patch e le stesse misure;
- [ ] confronto con siti veri, Helium contro Firefox, con lo stesso metodo;
- [ ] una build propria parte solo se una prova con argomenti GN mostra **almeno il 10%** di memoria privata in meno senza perdere PDF, video, DRM o
      videochiamate. Con i dati di oggi non è atteso;
- [ ] più utile: proporre a Helium le modifiche che servono, invece di mantenere un fork.

## Ripetere le misure

```
node scripts/bench-helium-ram.mjs                              # tutte le varianti, 3 giri
node scripts/bench-helium-ram.mjs --reps 1 --only base,limit4  # prova rapida
```

Altre opzioni: `--light` (pagine piccole, bastano 750 MB liberi), `--nav` (cache avanti/indietro), `--empty-only --idle 40` (pagina vuota a regime),
`--stress` (prove di tenuta). Lo script aspetta che ci sia abbastanza RAM e scarta i giri in cui scende sotto 250 MB. Con `--nav` valgono solo i giri della
base con «dalla cache 1».

La prima volta prepara il profilo di prova in 3 minuti e serve la rete, perché uBlock scarichi le liste. Con `--warm <cartella>` lo si riusa; altrimenti viene cancellato alla fine.

## Fonti

- Helium: [imputnet/helium](https://github.com/imputnet/helium), [imputnet/helium-windows](https://github.com/imputnet/helium-windows) (patch, `flags.gn`, tempi delle build in Actions)
- Chromium a 159.0.8154.112: [definizioni delle policy](https://github.com/chromium/chromium/tree/159.0.8154.112/components/policy/resources/templates/policy_definitions/Miscellaneous),
  `memory_saver_mode_policy.cc`, `enterprise_memory_limit_evaluator.cc`, `render_process_host_impl.cc`, `discard_eligibility_policy.cc`
- [Modello dei processi e isolamento dei siti](https://chromium.googlesource.com/chromium/src/+/HEAD/docs/process_model_and_site_isolation.md)
- [Build su Windows](https://chromium.googlesource.com/chromium/src/+/HEAD/docs/windows_build_instructions.md), [compilazione incrociata](https://chromium.googlesource.com/chromium/src/+/main/docs/win_cross.md)
- Chromium a 159.0.8154.112 per il secondo giro: `memory_saver_mode_policy.cc`, `back_forward_cache_impl.cc`, `gpu_process_host.cc`, `network_service_util_internal.cc`,
  `enterprise_memory_limit_pref_observer.cc`, [ripiego del processo GPU](https://chromium.googlesource.com/chromium/src/+/main/content/browser/gpu/fallback.md),
  [servizio di rete](https://chromium.googlesource.com/chromium/src/+/HEAD/services/network/README.md)
- uBlock di Helium: [imputnet/uBlock 1.77.4-5](https://github.com/imputnet/uBlock/releases/tag/1.77.4-5) (`js/storage.js`, `js/background.js`, `assets/assets.json`)
- Slimium: [paper](https://gts3.org/assets/papers/2020/qian:slimium.pdf), DOI 10.1145/3372297.3417866
- V8: [Oilpan come libreria](https://v8.dev/blog/oilpan-library), [GC per C++](https://v8.dev/blog/high-performance-cpp-gc), [V8 Lite](https://v8.dev/blog/v8-lite), [senza JIT](https://v8.dev/blog/jitless),
  [compressione dei puntatori](https://v8.dev/blog/pointer-compression)
- [Compilatore IDL di Blink](https://chromium.googlesource.com/chromium/src/+/master/third_party/blink/renderer/bindings/IDLCompiler.md)
- Edge passa a V8 e Blink: [The Register, 2018](https://www.theregister.com/2018/12/06/microsoft_edge_chromium/)
- Ricerca 2026: [Ladybird](https://ladybird.org/posts/alpha/), [FAQ Ladybird](https://ladybird.org/), [Ladybird novembre 2026](https://ladybird.org/newsletter/2026-11-30),
  [ottobre 2026](https://ladybird.org/newsletter/2026-10-31), [Servo 0.9.0](https://servo.org/blog/2026/12/11/servo-0.9.0-release/), [Servo download](https://servo.org/download/),
  [port Windows di WebKit, novembre 2025](https://iangrunert.pages.dev/2025/11/06/webkit-windows-port-update-november-2025.html),
  [javascript-zoo](https://github.com/ivankra/javascript-zoo) e [engines.json](https://zoo.js.org/engines.json),
  [Boa](https://github.com/boa-dev/boa), [Kiesel](https://codeberg.org/kiesel-js/kiesel), [Porffor](https://github.com/CanadaHonk/porffor), [Nova](https://github.com/trynova/nova),
  [WebAssembly in Hermes](https://tmikov.blogspot.com/2026/02/webassembly-comes-to-hermes_01829874520.html), [test262.fyi](https://test262.fyi/),
  [Chrome/Firefox/Safari/Edge su Mac, novembre 2026](https://cleanmymac.com/blog/firefox-vs-chrome-ram-usage)
