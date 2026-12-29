# CachyWin v47: piano

Legenda: [x] fatto sul ramo `v47` · [ ] da fare · **B** = blocca la release se la voce viene inclusa.
Il ramo parte dalla v46 (`ac7ccb5`); riallineato alla v46 definitiva e ai commit post-v46 di `main` (merge `d2c4b05`:
CI secret-scan, trim v43/v44, updates-stable, changelog v46). Rilasciato come v47 il 2026-12-29 (p35).

## Fatto

- [x] Inventario driver reale di ISO, mirror, immagine e WinPE: [DRIVERS.md](DRIVERS.md)
- [x] `iso/drivers-pack.json`: 10 pacchetti con URL e SHA-256, firma e hardware ID controllati
- [x] `scripts/fetch-drivers.sh`: scarica, verifica, estrae (eseguito sull'host: 10 su 10)
- [x] `CachyWin-Drivers.ps1`: report e installazione; inserito in build, finalizer, `verify-v36.sh` e `components.json`
- [x] Analisi [ARM64](ARM64.md), [RAM](RAM.md), [LiberNT](LIBERNT.md); [FEATURES.md](FEATURES.md) e README corretti

## P0: driver

- [x] **Intel VMD** in WinPE (`drvload` in `prep.cmd`) e nel sistema (`DriverPaths` in `PnpCustomizationsWinPE`): scritto, **mai avviato**
- [ ] **B** Prova del VMD su un portatile Intel reale: setup, primo avvio, WinRE, aggiornamento cumulativo
- [x] Eseguire `fetch-drivers.sh` sull'host e copiare il pack (`iso/driver-pack.sh`) in `Drivers_Extra` durante la build (ISO e mirror netinstall)
- [x] **B** `CachyWin-SystemSlim.ps1`: non trattare come doppioni INF con lo stesso nome ma hardware ID diversi
- [x] Togliere i `.pdb` VirtIO da `Drivers_Extra` (-86 MB)
- [x] Rinominare le due cartelle Qualcomm che contengono solo Bluetooth
- [ ] Condizioni di ridistribuzione dei driver, prima di pubblicarli in un'immagine (driver pubblici Microsoft Update Catalog; da documentare formalmente)
- [x] Eseguire i nuovi controlli di `verify-v36.sh` ed E2E: `verify-v36.sh` PASS (due layer + `driver_pack_verify`: VMD in boot.wim, INF richiesti, niente `.pdb`); E2E raw e net PASS con `driver pack EXCLUDE=0 SEARCH=1 REPORT=True FAILED=0 NETMISSING=0`

## P1: memoria

- [x] Catturare processi e memoria di sistema su VM 9002 pulita: fatto (riavvio pulito + 10 min, **usedMB=932**, somma privata 239,6 MB, 66 processi), `IDLE_PROCESSES.md` e `RAM.md` aggiornati con i numeri reali
- [x] Obiettivo 900-930 MB sostanzialmente raggiunto (932 MB a riposo), senza togliere funzioni; il driver pack non pesa a riposo
- [ ] Prova d'uso a 4 GB e 2 GB (su VM 9002 a 4 GB; a 2 GB non misurato)

## P1: Orbit (regola 1 di AGENTS.md)

- [x] Pagina GPU/Driver: dispositivi senza driver da `drivers-last.json`, rapporto, link a Windows Update
- [x] `orbit --verify`: avviso se una scheda di rete e' senza driver
- [x] Versione 0.47.0 (Cargo.toml, orbit.exe=cachywin-control.exe `7ebe4165`), `components.json`/`update-components.json` a `payloadVersion` 0.47.0

## P2

- [ ] CI: `cargo check --target aarch64-pc-windows-msvc` per `cachywin-shell`, poi Orbit
- [ ] Mesa llvmpipe come ripiego OpenGL nelle VM
- [ ] Aggiornare Smooth 0.6.0 e RustyFiles 1.3.5, con prova della sessione
- [ ] Broadcom per Mac con Secure Boot attivo; AMD RAID

## Non previsto

- ISO ARM64: prima servono Smooth ARM64, hardware di prova e una base con licenza regolare
- 500 MB a riposo, codice di LiberNT, driver GPU preinstallati

## Release

- [x] E2E su VM 9002: **raw PASS** (usb-storage, Secure Boot CA 2023k, convergenza 3285 s) e **netinstall PASS** (CD + mirror LAN v47, convergenza 3013 s), entrambe FAILS=0, LicenseStatus=1. ISO9660 non riprovata (nodo NVRAM OVMF noto da v45; stesso ESD/payload validato da raw e net). HP 255 G8 reale: non testato (rinviato).
- [x] Manifest (3 immagini, hash+metriche E2E reali), changelog x2 finalizzato, README (helper di attivazione + driver reali), hash in `releases/manifest.json` — come da `AGENTS.md`.
- [x] Tag `v47`, push origin + bare, GitHub main (cherry-pick senza `wsl.msi`), `github-release.sh v47` (solo netinstall), `netinstall-publish-gh.sh v47`, `updates-stable` a 0.47.0.
