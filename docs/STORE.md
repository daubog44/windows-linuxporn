# Programmi e gestori di pacchetti (CachyWin)

CachyWin **non ha Microsoft Store**. Per installare programmi comuni c'è **UniGetUI** (GUI) che unisce più
gestori. L'updater firmato di Orbit resta per i *componenti inclusi* in CachyWin; tutto il resto passa da
UniGetUI o dalla riga di comando.

## Cosa copre UniGetUI

| Gestore | Stato in CachyWin | Note |
|---------|-------------------|------|
| **winget** (`pinget`) | incluso | il client community, senza Microsoft Store |
| **Scoop** (main + extras) | **incluso, per utente** (v45) | niente amministratore; vedi sotto |
| **npm**, **pip**, **uv**, **cargo** | inclusi (Node, Python, Rust) | per linguaggi |
| **Chocolatey** | non preinstallato | si può installare da UniGetUI; richiede elevazione (vedi sotto) |
| **PowerShell Gallery** | non preinstallato | moduli PowerShell, se servono |
| **msstore** | assente | lo Store non c'è; vedi sotto |

## Scoop (v45)

Scoop è preinstallato **per utente** in `%USERPROFILE%\scoop` (nessun file di sistema, nessuna elevazione).
Lo installa `CachyWin-Scoop.ps1 -Install` al primo accesso, **offline** dal bundle in
`C:\Program Files\CachyWin\scoop` (core + bucket `main` ed `extras`, istantanea pinnata con SHA-256 nella
build). UniGetUI lo riconosce da solo quando `scoop` è nel PATH.

```powershell
C:\Program Files\CachyWin\CachyWin-Scoop.ps1 -Status      # installato? bucket? quanti manifest
C:\Program Files\CachyWin\CachyWin-Scoop.ps1 -Install     # (ri)installa per l'utente corrente
scoop search 7zip                                         # ricerca offline (i bucket sono locali)
scoop install 7zip                                        # installare un'app richiede la rete (come ogni gestore)
```

- **Offline**: ricerca e metadati funzionano senza rete (i bucket sono inclusi). **Installare** un'app
  scarica da internet, come con qualsiasi gestore.
- **Aggiornare i bucket** (`scoop update`) usa `git` (incluso). Il bundle è un'istantanea: invecchia finché
  non si fa `scoop update`.
- **Nuovi utenti**: Scoop è per-utente; su un secondo account va rieseguito `CachyWin-Scoop.ps1 -Install`
  (da provare/automatizzare su VM 9002 — p29).

## Chocolatey e PowerShell Gallery

Non preinstallati. Chocolatey duplica molti pacchetti di winget/Scoop e richiede elevazione per ogni
installazione: per questo è lasciato opzionale (si installa da UniGetUI se lo si vuole davvero). PowerShell
Gallery serve ai moduli PowerShell. Da valutare con misure su VM 9002 se il proprietario li vuole attivi.

## msstore senza Microsoft Store

La sorgente `msstore` di winget richiede il runtime dello Store, qui assente. Per i pacchetti UWP CachyWin
usa i `.msixbundle` già scaricati e verificati (es. FluentInfo via `scripts/fetch-store-msix.mjs`). Se serve
`wsreset -i` o un bridge Store leggero, è una scelta da documentare, non un default. **Da provare**: se
`pinget`/`winget` con `--source msstore` funziona senza l'app Store (atteso: no) — su VM 9002, p29.

## Camera / Orologio / Registratore vocale (v46 — stato)

Richiesti come app incluse. I pacchetti ufficiali dello Store sono **scaricabili** con lo strumento del
progetto `node --use-system-ca scripts/fetch-store-msix.mjs <ProductId> <arch> <out>` (va eseguito da
**Windows**, che si fida della CA privata «Microsoft Update Secure Server CA 2.1» dei server `fe3.delivery`:
il host Linux non la verifica, e `store.rg-adguard.net` blocca l'IP del datacenter con Cloudflare 403). Lo
SHA-256 è confrontato con quello del catalogo pubblico, quindi l'integrità è ancorata anche sopra quel TLS.

Scaricati e verificati (in cache `/root/cachywin-apps/`, nessun hash inventato):

| App | ProductId | Pacchetto (versione base dal catalogo) | Byte | SHA-256 |
| --- | --- | --- | --- | --- |
| Camera | `9WZDNCRFJBBG` | `Microsoft.WindowsCamera_2016.616.50.2070_neutral` | 27710618 | `22be1453ef130272f4d0e25da0e353adbc79b9534743957c6e065cf6c68de690` |
| Orologio | `9WZDNCRFJ3PR` | `Microsoft.WindowsAlarms_2021.2510.4.0_neutral` | 31538353 | `a5503788a1443a7bd4944659274c5c76f0493b02c67a55b54615c1ce1bf2a5b1` |
| Registratore | `9WZDNCRFHWKN` | `Microsoft.WindowsSoundRecorder_2017.510.2143.2070_neutral` | 16905213 | `dca8c2155d6550aa1477aaf15e380dfd8b0b036c4be0f85b1ac4fadc42984586` |

Dipendenze framework dichiarate (Orologio 2021): `Microsoft.UI.Xaml.2.8`, `Microsoft.NET.Native.Framework.2.2`,
`Microsoft.NET.Native.Runtime.2.2`, `Microsoft.VCLibs.140.00`, `Microsoft.VCLibs.140.00.UWPDesktop`,
`Microsoft.WindowsAppRuntime.1.5`. Molte sono **già presenti** su 26100 (Screenbox porta WinUI 2.8, NanaZip
porta VCLibs): la prova vera è se `Add-AppxProvisionedPackage` del pacchetto principale va a buon fine sulla VM
con i framework esistenti, aggiungendo come `parts` solo quelli mancanti. Il `fetch-store-msix.mjs` prende la
versione *base* del catalogo: per Camera/Registratore è vecchia (2016/2017) e Windows Update la aggiorna dopo
l'installazione.

**Decisione v46: NON integrati — rinviati a v47.** I pacchetti sono scaricati e verificati (tabella sopra), ma
l'integrazione offline (voci `parts` per le dipendenze mancanti, provisioning, voci Start, check `--verify` +
E2E) è un lavoro con dipendenze framework multiple e catena di verifica a sé, che non va infilato a ridosso del
rilascio di v46 (entrambe le E2E raw+netinstall sono già verdi; aggiungere ora rischierebbe una regressione non
necessaria). In v47: provare `Add-AppxProvisionedPackage` su VM 9002 partendo dai framework già presenti,
aggiungere come `parts` solo i mancanti, poi `--verify` + `scripts/e2e-test.sh`. Gli hash sopra restano validi
come punto di partenza (nessun hash inventato).

## aria2 e i download

`aria2c.exe` (incluso, vedi `docs/UPDATES.md`) accelera i download dell'updater di Orbit e di
`scripts/download-release.sh`. Scoop può usare aria2 (`scoop config aria2-enabled true`) se lo si desidera.

## Browser

Il browser incluso è **Helium**, installato per utente. Le estensioni si installano dallo store come sempre; `cachywin-tab-sleeper` arriva con CachyWin. Le policy di CachyWin stanno in `HKLM\SOFTWARE\Policies\Helium`. Scelte, misure della
RAM e alternative esaminate: [BROWSER.md](BROWSER.md).
