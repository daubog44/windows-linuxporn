#!/bin/bash
# CachyWin v45 - crea install.esd solid (LZMS) dai install*.swm di una ISO sorgente o di una cartella sources/.
# Serve a sostituire l'immagine LZX split (install.swm + install2.swm, ~5,5 GB) con un singolo ESD piu' piccolo.
#   Uso: iso/make-esd.sh <source.iso | dir-con-sources/> <out/install.esd>
# Vedi docs/IMAGES.md. Richiede wimlib-imagex (apt install wimtools).
set -euo pipefail
SRC="${1:?sorgente (ISO o cartella con sources/install*.swm)}"
OUT="${2:?file install.esd di destinazione}"
command -v wimlib-imagex >/dev/null || { echo "ERRORE: serve wimlib-imagex (apt install wimtools)"; exit 1; }

TMP="$(mktemp -d)"; MNT=""
cleanup() { [ -n "$MNT" ] && umount "$MNT" 2>/dev/null || true; rm -rf "$TMP"; }
trap cleanup EXIT

if [ -f "$SRC" ]; then
  MNT="$TMP/mnt"; mkdir -p "$MNT"; mount -o ro,loop "$SRC" "$MNT"; SWMDIR="$MNT/sources"
elif [ -d "$SRC/sources" ]; then SWMDIR="$SRC/sources"
else SWMDIR="$SRC"; fi

FIRST="$SWMDIR/install.swm"
[ -f "$FIRST" ] || FIRST="$(ls "$SWMDIR"/install*.swm 2>/dev/null | head -1)"
[ -n "${FIRST:-}" ] && [ -f "$FIRST" ] || { echo "ERRORE: install.swm non trovato in $SWMDIR"; exit 1; }

echo "Export solid ESD (LZMS) da $FIRST (+ parti) -> $OUT"
mkdir -p "$(dirname "$OUT")"
wimlib-imagex export "$FIRST" 1 "$OUT" --solid --compress=LZMS --ref "$SWMDIR/install*.swm"
BYTES=$(stat -c%s "$OUT")
echo "ESD=$BYTES B ($(numfmt --to=iec "$BYTES" 2>/dev/null))"
wimlib-imagex info "$OUT" | grep -iE 'Name|Size|Compression|Solid' || true
if [ "$BYTES" -ge 4294967296 ]; then
  echo "ATTENZIONE: ESD >= 4 GiB: NON entra in FAT32 (immagine raw .img). Opzioni:"
  echo "  - ISO9660 (ISO_APPEND=0): regge file >4 GiB, usa install.esd singolo;"
  echo "  - immagine raw .img (FAT32): usare uno split solido (wimlib-imagex split install.esd out.swm 3800)."
fi
echo "MAKE_ESD_DONE"
