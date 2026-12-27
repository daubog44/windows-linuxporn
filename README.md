# CachyWin

**Windows 11 IoT Enterprise LTSC 2024 — ISO custom in stile *Linuxporn***

[![CI](https://github.com/daubog44/windows-linuxporn/actions/workflows/ci.yml/badge.svg)](https://github.com/daubog44/windows-linuxporn/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/daubog44/windows-linuxporn?display_name=tag&sort=semver)](https://github.com/daubog44/windows-linuxporn/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

CachyWin è una ISO di **Windows 11 IoT Enterprise LTSC 2024** rifinita come un desktop Linux ben *riciato*:
sessione **senza Explorer** (barra Smooth + `cachywin-shell`), un centro di controllo scritto in Rust
(**Orbit**), decine di app offline con SHA-256, dieci temi e quattordici sfondi 4K, `dotfiles` applicabili
con un comando, strumenti da sviluppo pronti all'uso e aggiornamenti firmati. Tutto si installa **100% offline**.

> Progetto personale, non commerciale, per i PC e le VM di laboratorio del proprietario. La ISO deve restare
> **universale**: funziona su PC reali e su macchine virtuali, senza hardcoding specifico.

![Desktop CachyWin v43 — Fluent Dark](docs/screenshots/v43-desktop.png)

---

## Punti forti (v43)

- **Sessione *Smooth hybrid* senza Explorer** — barra Smooth (Start, Alt+Tab, impostazioni rapide, appunti,
  cattura) con `cachywin-shell` a tenere sfondo, icone e scorciatoie. Tre modi: `hybrid`, `explore`, `rollback`.
- **Orbit 0.44** (Rust + GPUI, ex *CachyWin Control*) — dieci pagine: ottimizzazioni con annullamento, avvii e
  servizi, backup, temi, scorciatoie, cartella Dev su altro disco/NAS, pagina **GPU/Vulkan**, aggiornamenti,
  rapporto diagnostico. CLI completa con `--verify`. `cachywin-control.exe` resta come copia identica.
- **Strumenti da sviluppo offline** — **Claude Code 2.1.358**, RTK 1.4.0 e **GitHub CLI** installati senza rete e
  nel PATH (nessuna credenziale inclusa). Voce nel menu Start e in WezTerm, quattro plugin ufficiali.
- **Aspetto** — 10 temi (Catppuccin Mocha/Macchiato, Rosé Pine, Aurora, Brace…) e 14 sfondi 4K; colori ricavati
  dal proprio sfondo. `CachyWin-Dotfiles.ps1` applica, salva, esporta e ripristina le configurazioni.
- **UniGetUI al posto del Microsoft Store** — il negozio è UniGetUI; il Microsoft Store resta assente.
- **Vulkan** — controllato e riparato da solo, calcolato dal processore (Mesa *lavapipe*) se nessuna scheda lo
  offre. **Upscayl** funziona anche in VM.
- **WSL a riposo** — si ferma quando non lo usa nessuno (RAM da ~2,1 GB a ~1,1 GB); pulsante *Spegni WSL* in Orbit.
- **Backup** — Veeam Agent + Backrest, spenti finché non servono.
- **Aggiornatore firmato** — Orbit scarica e applica le nuove versioni dei soli componenti CachyWin (manifest
  **Ed25519**), con backup e rollback automatici. Non tocca mai Windows Update.
- **Base pulita** — baseline Microsoft LTSC 2024 + layer MicroWin/ReviOS; manutenzione settimanale e self-heal
  delle policy che scrivono il proprio stato JSON.

Changelog completo: [`CHANGELOG.md`](CHANGELOG.md).

## Screenshot

| Fluent Dark | Rosé Pine | Sfondi inclusi |
|---|---|---|
| ![Desktop](docs/screenshots/v43-desktop.png) | ![Rosé Pine](docs/screenshots/v43-rose-pine.png) | ![Sfondi](docs/screenshots/v43-wallpapers.png) |

## Download e verifica

Le immagini si scaricano dalle **[Release](https://github.com/daubog44/windows-linuxporn/releases)**. Per via del
limite di 2 GiB per asset di GitHub, le ISO/USB sono divise in **parti `.part-aa`, `.part-ab`…**; `SHA256SUMS.txt`
contiene l'hash dei file interi e di ogni parte.

Modo più semplice — lo script riassembla e **verifica lo SHA-256** da solo:

```bash
# scarica, riassembla e verifica una variante dalla Release v43
bash scripts/download-release.sh v43 iso        # ISO offline normale
bash scripts/download-release.sh v43 usb        # chiavetta UEFI
bash scripts/download-release.sh v43 net         # netinstall (ISO piccola)
bash scripts/download-release.sh --list v43      # varianti disponibili
```

A mano:

```bash
# riassembla le parti e confronta con SHA256SUMS.txt
cat CachyWin-v43.iso.part-* > CachyWin-v43.iso
sha256sum -c SHA256SUMS.txt --ignore-missing
```

Scrittura del supporto: la ISO offline va su DVD, VM o **Ventoy**; la `.img` USB con `dd`/Rufus (modalità DD).

## Requisiti

- **RAM:** 4 GB (consigliati 8+). **Disco:** ~16 GB usati dopo l'installazione.
- **USB:** chiavetta da **16 GB** per la variante completa (la `.img` pesa ~8,6 GB).
- **Firmware:** UEFI, Secure Boot supportato. **Installazione 100% offline** (nessun account, nessuna rete).
- Variante **golden** VM-optimized: solo VM con lo stesso profilo hardware virtuale. Variante **netinstall**:
  rete cablata + mirror (LAN o GitHub).

## Struttura del repository

| Percorso | Contenuto |
|---|---|
| `iso/` | build/verify ISO (`build-v36.sh`, `verify-v36.sh`) + payload (`assets/` → `sources/$OEM$/$1/…`) |
| `control/cachywin-control/` | sorgente di **Orbit** (Rust + GPUI): centro di controllo e CLI `--verify` |
| `control/cachywin-shell/` | shell di sessione: sfondo, icone, scorciatoie, sorveglianza di Smooth |
| `golden/` | pipeline golden image (Audit Mode → sysprep → wimlib capture → ISO golden) |
| `scripts/` | release, sync, e2e, pubblicazione aggiornamenti/netinstall, download delle Release |
| `dotfiles/` | temi, sfondi e configurazioni applicabili con `CachyWin-Dotfiles.ps1` |
| `docs/` | documentazione tecnica, roadmap, baseline vs ISO standard |
| `releases/manifest.json` | versioni, dimensioni, SHA-256, metriche E2E |

## Build e CI

La build gira su host Linux (Proxmox). In sintesi:

```bash
bash scripts/fetch-apps.sh      # scarica e verifica le app incluse (fuori da git)
bash scripts/release.sh v43     # build ISO → verify due layer → manifest → commit/tag
```

La **CI** (`.github/workflows/`) su ogni push/PR: `bash -n` di tutti gli script, parsing dei `.ps1` con `pwsh`,
validazione dei JSON (manifest, cataloghi), controllo del manifest della versione, *secret scan*, e build/test
Rust dei crate (`cargo test`). Il workflow **release** parte sul tag `v*`, genera `SHA256SUMS.txt`, estrae le
note dal changelog e crea/aggiorna la Release.

## Documentazione

[Barra e scrivania](docs/SHELL.md) · [App incluse](docs/APPS.md) · [Scorciatoie](docs/SHORTCUTS.md) ·
[Aggiornamenti](docs/UPDATES.md) · [Backup](docs/BACKUP.md) · [Servizi](docs/SERVICES.md) ·
[Manutenzione](docs/MAINTENANCE.md) · [Cartella Dev e NAS](docs/DEV_NAS.md) · [WinRust](docs/WINRUST.md) ·
[Claude Code](docs/CLAUDE_CODE.md) · [GPU e Vulkan](docs/GPU_VULKAN.md) · [Netinstall](docs/NETINSTALL.md) ·
[Dotfiles](dotfiles/README.md) · [Prova su PC reale](docs/PHYSICAL_PC_TEST.md) ·
[Differenze dalla ISO standard](docs/BASELINE_VS_STANDARD.md) · [Roadmap](docs/ROADMAP.md)

## Crediti e licenze

Il codice e la documentazione **del progetto** (script, Orbit/`cachywin-shell`, pipeline, docs) sono rilasciati
con licenza **[MIT](LICENSE)**.

Componenti di terze parti restano dei rispettivi titolari con le loro licenze: la base Windows 11 IoT Enterprise
LTSC 2024 (Microsoft), i layer MicroWin/ReviOS, e tutte le app incluse (Smooth, Starship, RustyFiles, UniGetUI,
Upscayl, Obsidian, Veeam, Backrest, Claude Code, GitHub CLI, …). La cartella `iso/assets/oem/` è dell'autore e
resta di sua proprietà. CachyWin non è affiliato né sponsorizzato da Microsoft.

> *EN — CachyWin is a riced Windows 11 IoT Enterprise LTSC 2024 custom ISO: Explorer-less Smooth session,
> a Rust/GPUI control center (Orbit), offline apps, themes & dotfiles, Vulkan, and a signed updater. Fully
> offline install. Download from the Releases, verify with `SHA256SUMS.txt` or `scripts/download-release.sh`.*
