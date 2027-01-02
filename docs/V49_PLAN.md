# CachyWin v49: piano

Dopo la v48 (RAM nativa, taglio `IntelRST`, Helium con launcher ed estensione, Orbit 0.48). La v49
rende Helium piu' solido con gli aggiornamenti ufficiali, ripara la stampante PDF, taglia 62 MB di pool nelle VM VirtIO, misura la RAM delle
app aperte e prepara il test sul PC fisico.

## Fatto nel ramo `v49`

### Helium: aggiornamenti ufficiali senza perdere i flag

- Il collegamento Start che l'installer/aggiornamento ufficiale di Helium riscrive torna a `cachywin-helium.exe` da solo:
  - a ogni accesso e a ogni avvio del launcher, con `cachywin-helium.exe --cachywin-repair` (voce `CachyWinHelium` in
    `HKLM\Software\Microsoft\Windows\CurrentVersion\Run`): legge il `.lnk`, se non nomina il launcher lancia `CachyWin-Helium.ps1 -Links`
    (senza amministratore); se il collegamento e' stato tolto dall'utente non lo rimette;
  - `CachyWin-Helium.ps1 -Setup` (primo accesso e manutenzione settimanale) registra la voce Run, sistema il collegamento Start di
    tutti gli utenti e l'App Paths `chrome.exe` dell'utente (solo se punta a Helium, un Chrome vero resta com'e');
  - `CachyWin-SelfHeal.ps1` rilancia `-Setup` dopo gli aggiornamenti di Windows.
- Il launcher `cachywin-helium.exe` passa a 0.2.0; sempre caricati estensione `cachywin-tab-sleeper` (scarica le schede ferme da
  15 minuti), cache avanti/indietro a 1 pagina, limite di 4 processi renderer fino a 8 GB. Helium ufficiale continua ad aggiornarsi
  da solo (WinSparkle); il canale `cachy` resta opzionale.
- `orbit --verify` aggiunge il controllo `heliumRepair` (WARN finche' `-Setup` non e' passato su un PC aggiornato da v48).
- Prove: `test-helium-install.ps1` (collegamento riscritto -> riparato da `--cachywin-repair` e da `-Setup`), `test-helium.mjs --payload`
  (launcher vero con l'estensione accanto), test unitari Rust del launcher.

### Ricerca motori

- `docs/BROWSER.md`: sezione "Ricerca 2026: motori a confronto" con JavaScript (V8, JavaScriptCore, SpiderMonkey, Hermes,
  QuickJS, LibJS, Boa, Kiesel, Nova, Porffor), rendering/browser (Blink, Gecko, WebKit, Servo, Ladybird) e fonti.
- Verdetto: in Helium non si sostituiscono V8 e Blink senza riscrivere il browser; l'unica alternativa matura su Windows e' Firefox
  (RAM su Windows non misurata); Servo e Ladybird non sono da uso quotidiano; per la v49 resta Helium ufficiale.

### RAM delle app quando sono aperte

- `docs/APP_RAM.md`: tabella delle app Chromium/Electron/UWP e native, perche' i flag di Helium non si applicano a una finestra
  sola, configurazione Obsidian, limiti di `--js-flags`.
- `scripts/app-ram.ps1`: misura la memoria privata di un'app e dei suoi figli (sola lettura, chiude l'app che ha aperto), con
  `-Exe` e `-Arguments` per provare un flag. Le app non sono installate sul PC di sviluppo: valori da riempire misurando.

### PC fisico

- `docs/PHYSICAL_PC_TEST.md`: guida rapida per HP 255 G8 (backup, USB raw `_v48.img` o Ventoy con `CachyWin-v48-net.iso` + mirror
  LAN `/v48`, driver GPU da Windows Update, VMD su Intel, Wi-Fi/BT/stampante, HDR/HAGS/MPO, Veeam, Secure Boot CA 2023, cosa
  raccogliere, checklist, problemi noti).

### Stampante PDF e RAM (p41)

- [x] "Microsoft Print to PDF" errore 587: INF fuori dal catalogo Microsoft, riparato da `CachyWin-PrintToPdf.ps1` ([PRINT_TO_PDF.md](PRINT_TO_PDF.md))
- [x] Tag `HalD`: buffer di ricezione VirtIO, da 67 a 6,5 MB con `MergeableBuffers=1` ([RAM.md](RAM.md))
- [x] Controlli in `verify-v36.sh`, `e2e-test.sh` e Orbit; aggiornamento da v48 provato sulla VM 9002 con self-heal e manutenzione veri
- [x] Workflow del fork Helium spostato su D: (`ca9d2c6`), non ancora provato su un runner

### Indice aggiornamenti

- `payloadVersion` 0.49.0, Orbit 0.49.0 (controllo `heliumRepair`), `cachywin-helium.exe` 0.2.0, `components.json` rigenerato.

## Release (eseguito 2026-01-02)

- [x] Versione: Orbit **0.49.0** (`4a1a386e`), `cachywin-helium.exe` 0.2.0 (`824cbeba`), `payloadVersion` 0.49.0, `components.json` rigenerato
- [x] Build delle immagini (raw, ISO9660, netinstall): `verify-v36.sh` PASS (layer ISO9660 e raw `LAYER_OK`), netinstall `MIRROR_OK` (480 file, firma valida)
- [x] **E2E raw PASS** (`_v49.img`, usb-storage, Secure Boot CA 2023k, efidisk fresco, convergenza 3333 s) e **E2E netinstall PASS** (`_v49_net.iso` CD + mirror LAN `/v49`, 2967 s): FAILS=0, LicenseStatus=1, verify DevUser 90/0/0, SYSTEM 79/8/3 (HKCU), apps 25/25, driver pack `EXCLUDE=0 SEARCH=1 REPORT=True FAILED=0 NETMISSING=0`, Helium `REPAIR=1`, print to PDF `PRINTER=1 DRIVER=1 PORT=PORTPROMPT: PDF=%PDF- BYTES=80437 EV359=0`, VirtIO rx `MERGEABLE=1 NONPAGED_MB=54`
- [x] Manifest (3 entry, hash e metriche reali), tag `v49`, GitHub main senza `wsl.msi`, Release GitHub `v49` solo netinstall (`CachyWin-v49-net.iso` 843.161.600 B `7ef6dbf1`), `netinstall-v49`, `updates-stable` 0.49.0
- [x] Immagini: `_v49.iso` 7.636.754.432 B `5233e74d`, `_v49.img` 8.067.743.744 B `ee4a2c0d`, `_v49_net.iso` 843.161.600 B `7ef6dbf1`

## Aperto

- [ ] Test sul PC fisico HP 255 G8 con la v49 (guida `PHYSICAL_PC_TEST.md`); Intel VMD su portatile Intel reale. Sul PC di sviluppo il tag `HalD` segna 118 MB: non e' stato identificato il driver che li usa (nelle VM e' la scheda VirtIO, gia' ridotta)
- [ ] Build del fork Helium: GitHub rifiuta l'avvio ("Actions has been disabled for this repository") anche con le impostazioni del repository attive. Serve il proprietario (scheda Actions del fork / avvisi account / assistenza GitHub), poi
  `gh workflow run cachy-build.yml -R daubog44/helium-windows --ref cachy -f tag=0.23.4.1` ([HELIUM_BUILD.md](HELIUM_BUILD.md)). Resta opzionale: la v49 usa Helium ufficiale.
- [ ] Misurare le app con `scripts/app-ram.ps1` sul PC fisico e riempire i valori "da misurare" di `APP_RAM.md`.
- [ ] Windows Update che sostituisce il componente della stampante PDF (non provato; `CachyWin-PrintToPdf.ps1` e' richiamato da self-heal e manutenzione).
