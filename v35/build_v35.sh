#!/bin/bash
# CachyWin v35 = _v34.iso + script/verifier fixes (install.swm unchanged).
set -euo pipefail

ISO_DIR="/var/lib/vz/template/iso"
STAGE="/root/v35_iso"
WORK="/root/v35_work"
A="/root/v35_assets"
SRC_ISO="$ISO_DIR/_v34.iso"
SRC_USB="$ISO_DIR/_v34_usb8g.img"
OUT_ISO="$ISO_DIR/_v35.iso"
OUT_USB="$ISO_DIR/_v35_usb8g.img"
SRCMNT=/mnt/v35_src; USBMNT=/mnt/v35_usb; P2MNT=/mnt/v35_p2

cleanup() {
  umount "$USBMNT" 2>/dev/null || true
  [ -n "${LOOP:-}" ] && losetup -d "$LOOP" 2>/dev/null || true
  umount "$P2MNT" 2>/dev/null || true
  umount "$SRCMNT" 2>/dev/null || true
}
trap cleanup EXIT

for f in V35-AutoSetup.ps1 V35-PostBootFinalize.ps1 Tune-NetworkHardware-v35.ps1 Lock-AutoLogger.ps1 \
         README-CachyWin-v35.txt Win11_LTSC_CachyWin_Changelog.md tools/cachywin-control.exe; do
  test -s "$A/$f" || { echo "MISSING $A/$f"; exit 1; }
done
sed -i 's/\r$//' "$A"/*.ps1 "$A"/*.txt "$A"/*.md

echo "=== [1/5] Stage _v34.iso (without install.swm) ==="
df -h /var/lib/vz
cleanup
rm -rf "$STAGE" "$WORK"
mkdir -p "$STAGE" "$WORK" "$SRCMNT" "$USBMNT" "$P2MNT"
mount -o ro,loop "$SRC_ISO" "$SRCMNT"
(cd "$SRCMNT" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
chmod -R u+w "$STAGE"
GRAFTS=()
for s in "$SRCMNT"/sources/install*.swm; do GRAFTS+=("sources/$(basename "$s")=$s"); done
echo "SWM grafts: ${GRAFTS[*]}"

echo "=== [2/5] Apply v35 payload ==="
apply_payload() {  # $1 = root that contains sources/
  local R="$1" O="$1/sources/\$OEM\$/\$1"
  local S="$O/Windows/Setup/Scripts" C="$O/Program Files/CachyWin"
  rm -f "$S/V31-PostBootFinalize.ps1" "$S/V34-PostBootFinalize.ps1" "$C/README-CachyWin-v34.txt"
  cp -f "$A/V35-AutoSetup.ps1"            "$S/V30-AutoSetup.ps1"
  cp -f "$A/V35-PostBootFinalize.ps1"     "$S/V35-PostBootFinalize.ps1"
  cp -f "$A/Tune-NetworkHardware-v35.ps1" "$C/Tune-NetworkHardware.ps1"
  cp -f "$A/Lock-AutoLogger.ps1"          "$C/Lock-AutoLogger.ps1"
  cp -f "$A/README-CachyWin-v35.txt"      "$C/README-CachyWin-v35.txt"
  cp -f "$A/Win11_LTSC_CachyWin_Changelog.md" "$C/Win11_LTSC_CachyWin_Changelog.md"
  cp -f "$A/tools/cachywin-control.exe"   "$C/cachywin-control.exe"
}
apply_payload "$STAGE"

echo "=== [3/5] Patch _v35_usb8g.img part1 + extract part2 ==="
cp -f "$SRC_USB" "$OUT_USB"
PART_START=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $2}')
PART_END=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $3}')
PART_SECTORS=$((PART_END - PART_START + 1))
LOOP=$(losetup -f --show -o $((PART_START * 512)) --sizelimit $((PART_SECTORS * 512)) "$OUT_USB")
mount "$LOOP" "$USBMNT"
apply_payload "$USBMNT"
ls "$USBMNT/sources/\$OEM\$/\$1/Windows/Setup/Scripts/" "$USBMNT/sources/\$OEM\$/\$1/Program Files/CachyWin/"
sync; umount "$USBMNT"; losetup -d "$LOOP"; LOOP=""
dd if="$OUT_USB" of="$WORK/_v35_part2.img" bs=1M iflag=skip_bytes,count_bytes \
   skip=$((PART_START * 512)) count=$((PART_SECTORS * 512)) status=none
file "$WORK/_v35_part2.img"

echo "=== [4/5] Build _v35.iso ==="
xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/_v35_part2.img" \
  -appended_part_as_gpt -o "${OUT_ISO}.new" -graft-points "$STAGE" "${GRAFTS[@]}" && echo XOK
umount "$SRCMNT"
mv -f "${OUT_ISO}.new" "$OUT_ISO"
rm -rf "$WORK" "$STAGE"

echo "=== [5/5] Verify both layers (one mount at a time) ==="
trap - EXIT
bash "$A/verify_v35.sh"
echo "V35_BUILD_DONE"
