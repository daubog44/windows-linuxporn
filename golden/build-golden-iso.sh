#!/bin/bash
# CachyWin Golden Image - costruisce _golden.iso da _v36.iso + install.wim golden.
# Uso: golden/build-golden-iso.sh <install.wim> [out-iso]
# Riusa la struttura ISO v36 (graft-points), sostituisce solo sources/install*.swm con il WIM golden
# (split automatico in install.swm da 3800 MiB per compatibilita' FAT32/Windows setup).
set -euo pipefail
WIM="${1:?install.wim golden}"; OUT_ISO="${2:-/var/lib/vz/template/iso/_v36_golden.iso}"
SRC_ISO=/var/lib/vz/template/iso/_v36.iso
SRC_USB=/var/lib/vz/template/iso/_v36_usb8g.img
OUT_USB="${OUT_ISO%.iso}_usb8g.img"
STAGE=/root/golden_stage; WORK=/root/golden_work; M=/mnt/golden_src
rm -rf "$STAGE" "$WORK"; mkdir -p "$STAGE" "$WORK" "$M"
trap 'umount "$M" 2>/dev/null || true' EXIT
mount -o ro,loop "$SRC_ISO" "$M"
(cd "$M" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
umount "$M"; chmod -R u+w "$STAGE"
# Split WIM in parti da 3800 MiB (se il WIM e' > 4 GB)
if [ "$(stat -c%s "$WIM")" -gt 4000000000 ]; then
  wimlib-imagex split "$WIM" "$WORK/install.swm" 3800
else
  cp -f "$WIM" "$WORK/install.swm"
fi
ls -lh "$WORK"/install*.swm
# OEM provisioning payload: staged in the ISO root from the repo copy before packing
REPO="$(cd "$(dirname "$0")/.." && pwd)"
if [ -d "$REPO/iso/assets/oem" ]; then
  rm -rf "$STAGE/sources/oem"; mkdir -p "$STAGE/sources/oem"
  cp -a "$REPO/iso/assets/oem/." "$STAGE/sources/oem/"
  cp -f "$REPO/iso/assets/oem/oem.ps1" "$STAGE/sources/\$OEM\$/\$1/Windows/Setup/Scripts/oem.ps1" 2>/dev/null || true
fi
# Nuova USB img: copia partizione FAT32 v36 e sostituisce i file install*.swm al suo interno
cp -f "$SRC_USB" "$OUT_USB"
P1S=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $2}')
P1E=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $3}')
P1N=$((P1E - P1S + 1))
LOOP=$(losetup -f --show -o $((P1S*512)) --sizelimit $((P1N*512)) "$OUT_USB")
UMNT=$(mktemp -d /mnt/golden_usb.XXXXXX); mount "$LOOP" "$UMNT"
rm -f "$UMNT"/sources/install*.swm "$UMNT"/sources/install*.wim
cp -f "$WORK"/install*.swm "$UMNT/sources/"
sync; umount "$UMNT"; losetup -d "$LOOP"; rmdir "$UMNT"
dd if="$OUT_USB" of="$WORK/part2.img" bs=1M iflag=skip_bytes,count_bytes skip=$((P1S*512)) count=$((P1N*512)) status=none
xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/part2.img" \
  -appended_part_as_gpt -o "$OUT_ISO" -graft-points "$STAGE" "sources/install.swm=$WORK/install.swm" && echo XOK
rm -rf "$STAGE" "$WORK"
ls -lh "$OUT_ISO" "$OUT_USB"; sha256sum "$OUT_ISO" "$OUT_USB"
echo "GOLDEN_ISO_DONE: $OUT_ISO"
