# Immagini di CachyWin — leggere, tre artefatti (v45)

Obiettivo v45: **niente ISO ibrida da 17 GB**. La ISO v44 pesava ~17,5 GB perché portava il **doppio
payload**: lo stesso contenuto una volta nel filesystem ISO9660 e una seconda volta nella partizione FAT32
*appesa* alla ISO. v45 separa i casi d'uso in tre immagini, ognuna con **un solo payload**.

## I tre artefatti

| Variante | File | Per | Boot | Payload |
|----------|------|-----|------|---------|
| **raw** | `CachyWin-vNN.img` | chiavetta USB (dd/Rufus/Ventoy), PC reali | GPT + FAT32 (part. 1) | unico, FAT32 |
| **iso** | `CachyWin-vNN.iso` | VM, DVD, Ventoy, Rufus | ISO9660 + El Torito (UEFI `efisys`, BIOS `etfsboot`) | unico, ISO9660 |
| **net** | `CachyWin-vNN-net.iso` | installazione via rete + mirror | ISO9660 | minimo (scarica il resto) |

- La **raw `.img`** è l'immagine GPT+FAT32 a payload unico (già prodotta dalla build come `_vNN_usb8g.img`);
  con `ISO_APPEND=0` la build la copia anche in `_vNN.img` per pubblicarla come variante `raw`.
- La **ISO9660 pulita** (`ISO_APPEND=0`) non ha più la FAT32 appesa: ~8,6 GB invece di ~17,5 GB. Avvia UEFI
  via El Torito (`efi/microsoft/boot/efisys_noprompt.bin`) e BIOS via `boot/etfsboot.com`, esattamente come
  le ISO Windows ufficiali — quindi va su VM, DVD, Ventoy e Rufus.
- La **netinstall** resta invariata (`iso/build-netinstall.sh` + mirror).

`scripts/download-release.sh vNN raw|iso|net` scarica la variante giusta (aria2, verifica SHA-256).

> **Pubblicazione.** Su GitHub Releases va **solo la netinstall** (`CachyWin-vNN-net.iso`, più il mirror
> `netinstall-vNN`). Le immagini complete **raw** (`.img`) e **iso** (`.iso`) sono troppo grandi per GitHub e si
> pubblicano **fuori da GitHub** (Internet Archive / host del proprietario); dimensioni e SHA-256 reali di tutte e
> tre sono in `releases/manifest.json`.

## Come si costruisce

```bash
# 1) ESD universale una tantum (≈23 min): produce /root/install_base.esd (2,79 GiB)
bash iso/make-esd.sh /var/lib/vz/template/iso/_v35.iso /root/install_base.esd
# 2) ISO9660 pulita (niente FAT32 appesa) + immagine raw _vNN.img, payload unico, install.esd solido:
ISO_APPEND=0 ESD_FILE=/root/install_base.esd bash iso/build-v36.sh
# ISO ibrida storica (doppio payload, install*.swm, ~17 GB) — ripiego: nessun ESD_FILE, ISO_APPEND=1 (default)
bash iso/build-v36.sh
```

`verify-v36.sh` verifica due livelli: con `ISO_APPEND=1` la ISO9660 + la partizione appesa; con `ISO_APPEND=0`
la ISO9660 + la FAT32 dell'immagine raw.

## install.esd solid (riduzione dell'immagine del sistema)

Oltre al doppio payload, l'immagine del sistema oggi è un WIM LZX **split** (`install.swm` ~3,95 GB +
`install2.swm` ~1,6 GB ≈ 5,55 GB). Ricompresso **solid LZMS** in un singolo `install.esd` è più piccolo.

**Misura reale (28/12/2026, host Proxmox, `wimlib-imagex export … 1 … --solid --compress=LZMS`):**

| Sorgente | Dimensione | Note |
|----------|-----------|------|
| `install.wim` **golden** (LZX, apps incluse) | 5.639.021.459 B (5,25 GiB) | WIM golden esistente |
| → `install.esd` **solid LZMS** | 4.393.842.806 B (4,09 GiB) | −22 %, 22 min 47 s, ~5,3 GB RAM |
| `install*.swm` **base universale** (`_v35.iso`, LZX split ~5,55 GB) | 5.925.675.008 B (5,52 GiB) | split originale |
| → `install.esd` **solid LZMS** (v45) | **2.994.671.626 B (2,79 GiB)** | **−49 %**; **sta in FAT32** → ESD singolo per ISO e raw |

> Il golden ha le app già dentro: il suo ESD (4,09 GiB) **supera i 4 GiB** del limite FAT32. L'immagine di base
> *universale* (le app si installano al primo avvio, non sono nel WIM) è molto più piccola: **il suo ESD è 2,79 GiB**,
> sotto i 4 GiB → la v45 usa **un unico `install.esd`** sia nella ISO9660 sia nella FAT32 della raw. La build lo
> passa con `ESD_FILE=/root/install_base.esd` (prodotto una volta da `iso/make-esd.sh _v35.iso …`).

### Regola per il FAT32 (immagine raw .img)

- **ISO9660** (`iso`): regge file > 4 GiB → usa sempre `install.esd` singolo.
- **raw `.img`** (FAT32, limite 4 GiB/file): se l'ESD universale è < 4 GiB usa `install.esd` singolo; se ≥ 4 GiB,
  split solido (`wimlib-imagex split install.esd out.swm 3800`) e Setup legge `install.swm`/`install2.swm`.

`iso/make-esd.sh <ISO|dir> <out/install.esd>` produce l'ESD e avvisa se supera i 4 GiB.

## Budget stimato (universale, tutte le app offline)

| Pezzo | v44 (LZX split, doppio payload) | v45 (ESD, payload unico) — misura reale |
|-------|-------|------|
| immagine sistema | ~5,55 GB ×2 | **2,79 GB ×1** (install.esd universale) |
| boot.wim + resto sources | ~0,8 GB ×2 | ~0,8 GB ×1 |
| app offline | ~2,2 GB ×2 | ~2,2 GB ×1 |
| ReviOS/driver/WSL/payload | ~1,4 GB ×2 | ~1,4 GB ×1 |
| **ISO9660 totale** | **17,5 GB** | **7,68 GB** (`_v45.iso`, 7.676.416.000 B) |
| **raw .img totale** | ~8,5 GB (USB non pubblicata) | **8,00 GB** (`_v45.img`, 8.001.683.456 B, FAT32) |

La ISO9660 scende da 17,5 GB a **7,68 GB** (niente doppio payload + ESD −49 % sull'immagine di sistema). Per una
raw ancora più leggera (~5–6 GB) si spostano WSL (~0,5 GB) e le app pesanti in netinstall/online (già disponibile
come variante `net`).

## Fatto in v45 (p29)

1. ESD **universale** misurato: `iso/make-esd.sh _v35.iso` → **2,79 GiB** (< 4 GiB) → `install.esd` singolo per ISO e raw.
2. ESD integrato nella build: `ESD_FILE=` grafta `sources/install.esd` al posto di `install*.swm` (ISO9660 e FAT32);
   `verify-v36.sh` e il flusso netinstall/licenza (`oem.ps1`, `tpl_3.part`, `V36-AutoSetup.ps1`) accettano `install.esd`.
3. Tre immagini costruite e **avviate in UEFI con Secure Boot attivo** (VM 9002, efidisk pre-enrolled MS keys):
   `iso` e `raw` via E2E completo offline, `net` via E2E netinstall.
4. (Aperto) Ulteriore sfoltimento lingue/font/driver: possibile in una minor futura; non si tocca WinSxS a mano.
