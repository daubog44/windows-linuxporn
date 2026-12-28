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

## Come si costruisce

```bash
# ISO9660 pulita (niente FAT32 appesa) + immagine raw _vNN.img, payload unico:
ISO_APPEND=0 bash iso/build-v36.sh
# ISO ibrida storica (doppio payload, ~17 GB) — default, ancora disponibile come ripiego:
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
| → `install.esd` **solid LZMS** | **4.393.842.806 B (4,09 GiB)** | **−22 %**, 22 min 47 s, ~5,3 GB RAM |

> Il golden ha le app già dentro: il suo ESD (4,09 GiB) **supera i 4 GiB** del limite FAT32. L'immagine di base
> *universale* (le app si installano al primo avvio, non sono nel WIM) è più piccola: il suo ESD solido dovrebbe
> stare sotto i 4 GiB — **da misurare in build** con `iso/make-esd.sh _v35.iso /root/install.esd`.

### Regola per il FAT32 (immagine raw .img)

- **ISO9660** (`iso`): regge file > 4 GiB → usa sempre `install.esd` singolo.
- **raw `.img`** (FAT32, limite 4 GiB/file): se l'ESD universale è < 4 GiB usa `install.esd` singolo; se ≥ 4 GiB,
  split solido (`wimlib-imagex split install.esd out.swm 3800`) e Setup legge `install.swm`/`install2.swm`.

`iso/make-esd.sh <ISO|dir> <out/install.esd>` produce l'ESD e avvisa se supera i 4 GiB.

## Budget stimato (universale, tutte le app offline)

| Pezzo | Oggi (LZX split, doppio payload) | v45 (ESD, payload unico) |
|-------|-------|------|
| immagine sistema | ~5,55 GB ×2 | ~3,5–3,9 GB ×1 (ESD universale, da misurare) |
| boot.wim | ~0,4 GB ×2 | ~0,4 GB ×1 |
| app offline | ~2,2 GB ×2 | ~2,2 GB ×1 (o in netinstall per la raw leggera) |
| driver (solo LAN/Wi-Fi/storage + Intel VMD/RST) | ~0,2 GB | ~0,2 GB |
| **ISO/raw totale** | **~17,5 GB** | **~6–6,5 GB** (tutte le app offline) |

Per una raw ancora più leggera (~4–5 GB) si spostano WSL (~0,5 GB) e le app pesanti in netinstall/online.

## Da fare / provare (p29)

1. `iso/make-esd.sh _v35.iso` per misurare l'ESD **universale** e decidere single vs split per la .img.
2. Integrare l'ESD nella build (graft `sources/install.esd` al posto di `install*.swm`; aggiornare
   `verify-v36.sh` che oggi controlla `install*.swm`).
3. Costruire e **avviare** le tre immagini: UEFI e BIOS, VM 9002, Ventoy, Rufus, chiavetta reale; **Secure Boot
   attivo** con CA 2023 (`docs/SECURITY.md`).
4. Togliere dal payload lingue/font CJK/OCR inutili e driver non essenziali; non toccare WinSxS a mano.
5. E2E completo (install pulito offline) su `iso` e `raw`; `LicenseStatus=1`, `orbit --verify` FAIL=0.
