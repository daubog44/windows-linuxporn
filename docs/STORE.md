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

## aria2 e i download

`aria2c.exe` (incluso, vedi `docs/UPDATES.md`) accelera i download dell'updater di Orbit e di
`scripts/download-release.sh`. Scoop può usare aria2 (`scoop config aria2-enabled true`) se lo si desidera.
