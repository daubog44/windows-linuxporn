# CachyWin v48: piano

Ramo `v48` = merge di `v48-ram` + `v48-helium`, da `main` = v47 (`cc870d1`).
Legenda: [x] fatto e provato · [~] scritto, non ancora provato dove serve · [ ] da fare · **B** = blocca la release.
Numeri e metodo: [RAM.md](RAM.md), [BROWSER.md](BROWSER.md) (configurazione e misure Helium), [HELIUM_BUILD.md](HELIUM_BUILD.md) (fork, CI).

## RAM a riposo: fatto

- [x] Sonda nativa `control/cachywin-memprobe` e `scripts/ram-probe.sh`: niente WMI ne' PowerShell
- [x] Base corretta della v47: 851 MB a 5 minuti (non 932)
- [x] Mappa dei consumatori: processi con i servizi, sessioni ETW, pagine per uso ([IDLE_PROCESSES.md](IDLE_PROCESSES.md))
- [x] Taglio `IntelRST`: -10 MB, 3 avvii con e 3 senza; applicato con lo script vero, self-heal riuscito
- [x] Misurati e scartati: hypervisor spento (-28 MB ma toglie WSL2 e Hyper-V), balloon (0)
- [x] Controlli in `verify-v36.sh` ed `e2e-test.sh`, hash in `components.json`
- [x] `orbit --verify` come DevUser: PASS=86 WARN=1 FAIL=0 (il WARN era lo script cambiato a mano rispetto all'indice v47; rigenerato l'indice in v48)
- [x] Funzioni con il taglio attivo: ricerca Windows Update, DISM CheckHealth, WinRE, SMB, audio, `bthserv`, HNS, hypervisor
- [x] Stampa verso una stampante di rete (porta 9100), WSL2 (avvia il kernel), `vmcompute`, Impostazioni
- [x] Controllo E2E *intel rst trace* provato nei due versi: FAIL sulla v47 intatta, PASS con lo script v48

## Helium: fatto sulla build ufficiale

- [x] `cachywin-helium.exe`: flag per la cache avanti/indietro e, fino a 8 GB di RAM, per il limite dei processi. Test di unità 4 su 4; su runner Windows
      link https, collegamento Start e App Paths aprono Helium con i flag e l'indirizzo intero
- [x] `CachyWin-Helium.ps1 -Setup`: ProgID, App predefinite, Start. Rilanciato l'installer di Helium, il nostro ProgID resta e `-Setup` ripara Start
- [x] Pin di Smooth con l'identità di Helium: provato il valore scritto e l'apertura con `shell:AppsFolder`, **non** la barra vera
- [x] Estensione `cachywin-tab-sleeper`, con attesa ridotta: scarica solo la scheda ferma, 6 giri su 6. La versione da 15 minuti cambia solo il numero
- [x] `ExtensionInstallForcelist` da un nostro server: Chromium la segna `[BLOCKED]` fuori da un dominio. Si usa `--load-extension`
- [x] Misure di RAM con `scripts/bench-helium-ram.mjs`: [BROWSER.md](BROWSER.md)
- [x] Controlli in `verify-v36.sh`, `e2e-test.sh` e Orbit (`audit.rs`): eseguiti in E2E v48
- [ ] Limite di 4 processi in uso reale su un PC da 8 GB: misurato con le pagine di prova, non nell'uso di giorni

## Helium: fork e CI (canale opzionale)

- [x] Fork pubblico [daubog44/helium-windows](https://github.com/daubog44/helium-windows), ramo `cachy`, tre patch in `patches/cachywin/`
- [x] Controllo giornaliero delle release: eseguito, ha trovato la 0.23.4.1 e ha avviato la build
- [x] Le tre patch si applicano a Chromium 159.0.8154.112 dopo tutte quelle di Helium
- [~] Build x64 a fasi su `windows-2025`: run `52674384060` **fallita dopo 19m48s per disco C: pieno sul runner** ([stato](HELIUM_BUILD.md#stato)).
      Il canale `cachy` resta opzionale; la ISO v48 porta Helium ufficiale + launcher + estensione
- [x] Canali `official` e `cachy` in `CachyWin-Helium.ps1`: aggiornamento, rifiuto di un SHA-256 sbagliato, ripiego sull'ufficiale, ritorno alla
      versione precedente con profilo intatto. Per `cachy` si è usato l'installer ufficiale: quello nostro non esiste ancora
- [~] `helium-channel.py`: `--check` eseguito; il rinnovo completo del catalogo no
- [ ] Dopo la prima prerelease: rinnovare il catalogo, provare DRM, SmartScreen e RAM della build nostra

## Release (eseguito 2026-12-31)

- [x] **B** Versione: `payloadVersion` in `scripts/update-components.json` e Orbit a **0.48.0**, `orbit.exe` ricompilato, poi `scripts/update-publish.sh index`
- [x] **B** Build delle immagini (raw, ISO9660, netinstall), `verify-v36.sh`: layer ISO9660 e raw `LAYER_OK`, netinstall `MIRROR_OK` (480 file, firma valida)
- [x] **B** E2E da installazione pulita su VM 9002: **raw PASS** (usb-storage, Secure Boot CA 2023k, convergenza 3287 s) e **netinstall PASS** (CD + mirror LAN v48, convergenza 3001 s), FAILS=0, LicenseStatus=1, verify DevUser PASS=88 FAIL=0, Orbit 0.48.0
- [~] In VM, dopo il primo accesso: link da un'altra app, pin di Smooth, Alt+B e menu Start aprono Helium con i flag (`helium://version`), e
      `helium://policy` non mostra errori. In E2E sono verificati launcher, ProgID, collegamento Start, estensione e policy; il lancio da link/Alt+B e' provato sul PC di sviluppo (`test-helium.mjs --payload`), non automatizzato in VM
- [x] Manifest (3 entry, hash e metriche reali), tag `v48`, pubblicazione: GitHub solo netinstall (`CachyWin-v48-net.iso`), mirror `netinstall-v48`, `updates-stable` 0.48.0

## Aperto (non blocca)

- [x] (risolto nella v49, [PRINT_TO_PDF.md](PRINT_TO_PDF.md)) **"Microsoft Print to PDF" non si installa** (PrintService evento 359, errore 587 a ogni avvio). Succede gia' sulla v47 intatta:
      non dipende dal taglio, ma la v47/v48 escono senza stampante PDF
- [ ] Bluetooth e audio: verificato solo che i servizi partano, la VM non ha radio ne' scheda audio di prova
- [ ] PC reale con Intel VMD: avvio e aggiornamento del driver con la traccia spenta
- [ ] RAM a riposo su un PC fisico (driver GPU, 8 e 16 GB)
- [x] (risolto nella v49, [RAM.md](RAM.md)) Tag di pool `HalD`, 67 MB fissi: non dipende da RAM installata ne' da hypervisor. Serve un dump o WinDbg per trovare chi lo alloca
- [ ] Uso reale con 2 GB: misurato solo il riposo, non il lavoro con browser aperto
- [ ] PC aggiornati da v47 senza reinstallare: `CachyWin-Smooth.ps1 -Pins` una volta, per il pin con l'identità nuova. Le associazioni si sistemano al
      primo `CachyWin-FileAssoc.ps1` lanciato dall'utente: la manutenzione gira come SYSTEM e non cambia le sue scelte
- [ ] Build custom Helium (canale `cachy`): correggere il workflow del fork (disco C: pieno) e produrre la prima prerelease
- [ ] ARM64, 500 MB RAM: fuori portata per la v48
