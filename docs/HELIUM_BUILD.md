# Helium: build CachyWin e aggiornamenti (v48)

Fork: <https://github.com/daubog44/helium-windows>. `main` è lo specchio di [imputnet/helium-windows](https://github.com/imputnet/helium-windows),
`cachy` (predefinito) contiene solo i nostri file. `cachy-test` prova la configurazione CachyWin sulla build **ufficiale**.

**Predefinita resta la build ufficiale** con i flag di `cachywin-helium.exe` ([BROWSER.md](BROWSER.md)). La build nostra è un canale facoltativo.

## Come si aggiorna, in breve

1. Ogni giorno alle 05:23 UTC `cachy-watch.yml` legge l'ultima release ufficiale.
2. Se è nuova, scarica i soli file toccati dalle patch, applica le patch di Helium e poi le nostre. Richiede meno di un minuto.
3. **Si applicano**: parte `cachy-build.yml`, che compila, prova l'installer e pubblica la prerelease `X.Y.Z.W-cachy.N`.
4. **Non si applicano**: apre una segnalazione nel fork e non compila nulla.
5. Sull'host, `scripts/helium-channel.py` rinnova il catalogo e `scripts/update-publish.sh publish` lo firma. È **un passo manuale**.
6. Orbit porta il catalogo sui PC. Chi ha scelto il canale `cachy` aggiorna con `CachyWin-Helium.ps1 -Update`.

Se la nostra build manca o è più vecchia, il catalogo ha `"cachy": null` e chi è sul canale `cachy` riceve **l'ufficiale**. Una correzione di
sicurezza non aspetta mai una patch per la RAM. Lo decidono sia `helium-channel.py` sia `CachyWin-Helium.ps1`, indipendentemente.

## Perché non c'è mai un rebase

Nessun file ufficiale viene modificato a mano. `cachywin/overlay.sh <tag>` prende l'albero del tag ufficiale, ci mette sopra `cachywin/`,
`patches/cachywin/` e i workflow, aggiunge `series.add` in coda a `patches/series` e controlla che la versione sia quella chiesta. L'unica cosa che può
rompersi con una versione nuova sono le tre patch.

| File del fork | Cosa fa |
| --- | --- |
| `cachywin/overlay.sh` | tag ufficiale + file nostri |
| `cachywin/check_patches.py` | controllo rapido delle patch, senza scaricare Chromium |
| `cachywin/smoke.ps1`, `test-helium.mjs` | installa il pacchetto e prova HTTPS, cache a 1 pagina, scarico delle schede |
| `.github/workflows/cachy-watch.yml` | controllo giornaliero |
| `.github/workflows/cachy-build.yml` | controllo, 15 fasi, pacchetto, prova, prerelease |
| `.github/workflows/cachy-stage.yml` | una fase su `windows-2025`: al massimo 5 ore e mezza, poi passa l'albero alla successiva come artifact |

Le copie in `docs/helium-patches/` sono l'originale commentato; quelle compilate stanno in `patches/cachywin/` del fork. Vanno cambiate insieme.

## Rispetto alla build ufficiale

| | Ufficiale | CachyWin |
| --- | --- | --- |
| Architetture | x64, ARM64 | solo x64 |
| Runner | Depot, 64 core: 57 minuti | GitHub gratuito, 4 core: più fasi, ordine di grandezza **38 ore** (ungoogled-chromium, stessa versione di Chromium) |
| Firma Authenticode (`AZURE_*`) | sì | **no**: SmartScreen può avvisare, possibili falsi positivi di antivirus e anti-cheat |
| Widevine VMP (`EVS_*`) | sì | **no**: Netflix e simili possono scendere di qualità o non funzionare |
| WinSparkle (`WINSPARKLE_ED_KEY`, `WINSPARKLE_AUTHENTICODE_ORG`) | sì | non compilato: senza le due variabili `gn.py` non lo attiva, e la CI si ferma se lo trova in `args.gn` |
| Componenti (liste, certificati) | automatici | automatici: non dipendono da WinSparkle |

Nessun segreto nel fork: serve solo il `GITHUB_TOKEN` del workflow. La chiave Ed25519 di Orbit resta sull'host e non va mai su un runner.

## Chi aggiorna cosa

- **Canale `official`** (predefinito): Helium si aggiorna da solo con WinSparkle. **Non esiste una policy per spegnerlo**: dipende da una preferenza del
  profilo («Allow automatic browser updates») che ferma anche i componenti. Spegnerla per far decidere tutto a Orbit ritarderebbe le correzioni di
  sicurezza fino alla nostra pubblicazione, quindi resta accesa.
- **Canale `cachy`**: niente updater interno, l'unico proprietario è il catalogo firmato di Orbit.

```
CachyWin-Helium.ps1 -Status
CachyWin-Helium.ps1 -Channel cachy -Update       # passa alla build CachyWin (o all'ufficiale se non c'e')
CachyWin-Helium.ps1 -Channel official -Update    # torna indietro
CachyWin-Helium.ps1 -Rollback                    # versione precedente installata da qui
```

Vale per l'utente che lo lancia, a Helium chiuso, senza amministratore. L'installer si accetta solo con dimensione e SHA-256 del catalogo, che arriva
dal manifest Ed25519. La versione nell'eseguibile resta numerica: la revisione sta nel tag, nel catalogo e in `cachywin.json` accanto a `chrome.dll`. Un
aggiornamento ufficiale crea una cartella nuova, quindi quel segno non resta mai attaccato alla build sbagliata.

**Ritorno indietro**: l'installer di Chromium rifiuta una versione più vecchia, quindi lo script disinstalla (il profilo resta) e rimette quella precedente. Se
cambia la major di Chromium, prima dell'aggiornamento copia il profilo senza le cache in `%LOCALAPPDATA%\CachyWin\helium\profile` e lo rimette al
ritorno; quello più recente resta in `User Data.<versione>`. Funziona solo tra versioni installate da questo script, non dopo un aggiornamento interno.

## Procedure

**Una patch non si applica più**

1. Aprire la segnalazione nel fork: il registro dice quale file e quale blocco.
2. Correggere la patch in `patches/cachywin/` sul ramo `cachy` e nella copia in `docs/helium-patches/`.
3. In locale (Linux): `bash cachywin/overlay.sh <tag>` in un clone di prova, poi `python3 cachywin/check_patches.py`.
4. `gh workflow run cachy-watch.yml -R daubog44/helium-windows -f tag=<tag>`.

**Ripetere una build**: `gh run rerun <id> --failed`, oppure una revisione nuova con `gh workflow run cachy-build.yml -f tag=<tag> -f rev=2`. Il controllo
giornaliero non ripete da solo una versione già tentata: una build rotta non deve occupare i runner ogni giorno.

**Pubblicare sui PC** (host Proxmox, dopo aver alzato `payloadVersion`)

```
python3 scripts/helium-channel.py          # scarica gli installer, ricalcola SHA-256, scrive il catalogo
scripts/update-publish.sh index            # poi commit
scripts/update-publish.sh publish --notes "Helium X.Y.Z.W"
```

**Allineare `main`**: `gh repo sync daubog44/helium-windows -b main`. Serve solo per consultazione, la CI legge i tag direttamente da upstream.

## Rischi

1. **Ritardo**: 12 release in un mese (17 novembre - 18 dicembre 2026), una ogni 2,8 giorni circa. Con build di 38 ore il canale `cachy` sarà spesso
   indietro: per questo il ripiego è automatico e il canale non è predefinito.
2. **Una build alla volta**: se ne arriva un'altra aspetta, e in coda resta solo la più recente.
3. **Binari non firmati** e **DRM ridotto**: vedi la tabella.
4. **Runner gratuiti**: disco e durata possono cambiare senza preavviso. Ogni fase stampa lo spazio libero.
5. **Nome e marchio**: le note di rilascio dicono che è una build non ufficiale. I problemi di questa build non vanno segnalati a Helium.
6. GitHub spegne i controlli pianificati dopo 60 giorni senza attività nel fork: riattivarli dalla pagina Actions.

Rendere `cachy` predefinito ha senso solo dopo 3-4 release di fila senza interventi manuali e con un vantaggio misurato rispetto alla build ufficiale con i flag.

## Stato

Al 2/1/2027.

| Cosa | Stato |
| --- | --- |
| Patch su Helium 0.23.4.1 (Chromium 159.0.8154.112) | **si applicano**, dopo tutte quelle di Helium; `lint.py` di Helium senza errori |
| `cachy-watch.yml` | **eseguito**: ha trovato la versione e avviato la build |
| Build `0.23.4.1-cachy.1` | **fallita** dopo 19 minuti e 48 secondi ([run 52674384060](https://github.com/daubog44/helium-windows/actions/runs/52674384060)): C: del runner pieno mentre scompattava Chromium |
| Workflow su D: | **corretto e pubblicato** sul ramo `cachy` (`ca9d2c6`). La riscrittura dei percorsi è provata su una copia delle azioni ufficiali; **su un runner non è mai girata** |
| Nuova build | **non avviata**: GitHub risponde `HTTP 422: Actions has been disabled for this repository` |
| Pacchetto, prova della build, prerelease | **mai eseguiti**: vengono dopo la compilazione. Nessun artifact e nessun installer nostro esistono ancora |
| Fallimento di una patch e apertura della segnalazione | mai capitato, quindi non provato |
| `CachyWin-Helium.ps1`: aggiornamento, rifiuto di uno SHA-256 sbagliato, ripiego sull'ufficiale, ritorno 0.23.4.1 -> 0.23.1.1 con profilo intatto | **provato** su runner Windows; per `cachy` con l'installer ufficiale al posto del nostro |
| Copia e ritorno del profilo al cambio di major di Chromium | non provato |
| `helium-channel.py` | provato `--check`; la scrittura del catalogo no |

### Disco

I runner gratuiti hanno 25 GB liberi su C: e 220 su D:. Le azioni ufficiali usano il percorso fisso `C:\helium-windows`. Il passo «Build on D» di
`cachy-stage.yml` lo cambia in `D:\helium-windows` nella sola copia di lavoro, dopo l'overlay: nessun file ufficiale è modificato nel fork. Sposta su D:
anche `TEMP`, `TMP` e le cache di pip e npm, e si ferma subito se resta un percorso su C: o se D: ha meno di 150 GB liberi. La cartella delle uscite e
`package.py` seguono. Non è detto che 220 GB bastino: sorgenti, uscite e archivio da passare alla fase successiva stanno insieme sullo stesso disco.

### Cosa manca

1. **Sbloccare Actions** (proprietario). Le impostazioni del repository risultano già attive (`enabled: true`, `allowed_actions: all`) e il ramo si
   aggiorna, ma ogni avvio viene rifiutato; anche il controllo giornaliero non gira dal 30 dicembre. Il blocco non si vede dall'API: guardare la scheda Actions
   del fork e gli avvisi dell'account, e se serve scrivere all'assistenza GitHub.
2. `gh workflow run cachy-build.yml -R daubog44/helium-windows --ref cachy -f tag=0.23.4.1`, poi leggere «Disk left» alla fine della prima fase.
3. Se è verde c'è una prerelease e si passa a «Pubblicare sui PC». Se una fase fallisce, `gh run rerun <id> --failed` riparte da quella.

Nel frattempo non cambia nulla per i PC: resta Helium ufficiale.
