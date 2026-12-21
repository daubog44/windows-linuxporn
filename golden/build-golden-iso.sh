#!/bin/bash
# CachyWin Golden Image - costruisce la ISO golden da una ISO sorgente + install.wim golden.
# Riusa la struttura della ISO sorgente (graft-points) e sostituisce solo sources/install*.swm
# con il WIM golden (split automatico in parti da 3800 MiB per compatibilita' FAT32/Windows Setup).
#
# Uso: golden/build-golden-iso.sh <install.wim> [out-iso] [src-iso]
#   install.wim : WIM golden prodotto da golden/capture-wim.sh
#   out-iso     : default /var/lib/vz/template/iso/_v39_golden.iso
#   src-iso     : ISO sorgente da cui ereditare boot/$OEM$/payload
#                 (default: ${SRC_ISO:-/var/lib/vz/template/iso/_v36.iso})
# Dopo la build esegue la STESSA verifica di iso/verify-v36.sh sui due layer (ISO9660 + FAT32).
set -euo pipefail
WIM="${1:?install.wim golden}"
OUT_ISO="${2:-/var/lib/vz/template/iso/_v39_golden.iso}"
SRC_ISO="${3:-${SRC_ISO:-/var/lib/vz/template/iso/_v36.iso}}"
SRC_USB="${SRC_USB:-${SRC_ISO%.iso}_usb8g.img}"
OUT_USB="${OUT_ISO%.iso}_usb8g.img"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
STAGE=/root/golden_stage; WORK=/root/golden_work; M=/mnt/golden_src
test -f "$WIM"     || { echo "WIM non trovato: $WIM"; exit 1; }
test -f "$SRC_ISO" || { echo "ISO sorgente non trovata: $SRC_ISO"; exit 1; }
test -f "$SRC_USB" || { echo "USB sorgente non trovata: $SRC_USB"; exit 1; }
echo "SRC_ISO=$SRC_ISO  SRC_USB=$SRC_USB"
echo "OUT_ISO=$OUT_ISO  OUT_USB=$OUT_USB"

rm -rf "$STAGE" "$WORK"; mkdir -p "$STAGE" "$WORK" "$M"
trap 'umount "$M" 2>/dev/null || true' EXIT

# --- stage della ISO sorgente senza i vecchi install*.swm --------------------
mount -o ro,loop "$SRC_ISO" "$M"
(cd "$M" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
umount "$M"; chmod -R u+w "$STAGE"

# --- split del WIM golden in parti da 3800 MiB (se > ~4 GB) -------------------
if [ "$(stat -c%s "$WIM")" -gt 4000000000 ]; then
  wimlib-imagex split "$WIM" "$WORK/install.swm" 3800
else
  cp -f "$WIM" "$WORK/install.swm"
fi
ls -lh "$WORK"/install*.swm
# graft di TUTTE le parti prodotte dallo split (install.swm, install2.swm, ...): in precedenza
# veniva iniettata solo la prima parte e l'immagine risultava incompleta/non installabile.
GRAFTS=()
for s in "$WORK"/install*.swm; do GRAFTS+=("sources/$(basename "$s")=$s"); done
echo "SWM grafts: ${GRAFTS[*]}"

# --- cartella OEM dal repo (come la ISO normale) -----------------------------
if [ -d "$REPO/iso/assets/oem" ]; then
  rm -rf "$STAGE/sources/oem"; mkdir -p "$STAGE/sources/oem"
  cp -a "$REPO/iso/assets/oem/." "$STAGE/sources/oem/"
  cp -f "$REPO/iso/assets/oem/oem.ps1" "$STAGE/sources/\$OEM\$/\$1/Windows/Setup/Scripts/oem.ps1" 2>/dev/null || true
fi

# --- USB img golden: copia la partizione FAT32 sorgente e sostituisce gli swm -
cp -f "$SRC_USB" "$OUT_USB"
P1S=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $2}')
P1E=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $3}')
P1N=$((P1E - P1S + 1))
LOOP=$(losetup -f --show -o $((P1S*512)) --sizelimit $((P1N*512)) "$OUT_USB")
UMNT=$(mktemp -d /mnt/golden_usb.XXXXXX); mount "$LOOP" "$UMNT"
rm -f "$UMNT"/sources/install*.swm "$UMNT"/sources/install*.wim
cp -f "$WORK"/install*.swm "$UMNT/sources/"
sync; umount "$UMNT"; losetup -d "$LOOP"; rmdir "$UMNT"
dd if="$OUT_USB" of="$WORK/part2.img" bs=1M iflag=skip_bytes,count_bytes \
   skip=$((P1S*512)) count=$((P1N*512)) status=none

# --- build ISO golden (boot BIOS+UEFI, partizione FAT32 appesa come GPT) ------
xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/part2.img" \
  -appended_part_as_gpt -o "$OUT_ISO" -graft-points "$STAGE" "${GRAFTS[@]}" && echo XOK
rm -rf "$STAGE" "$WORK"
ls -lh "$OUT_ISO" "$OUT_USB"; sha256sum "$OUT_ISO" "$OUT_USB"

# --- stessa verifica di iso/verify-v36.sh sui due layer della ISO golden ------
echo "=== Verifica golden (riuso iso/verify-v36.sh sui due layer) ==="
OUT_ISO="$OUT_ISO" OUT_USB="$OUT_USB" bash "$REPO/iso/verify-v36.sh"
echo "GOLDEN_ISO_DONE: $OUT_ISO"
