#!/bin/bash
set -euo pipefail
A=/root/v35_assets
OUT_ISO=/var/lib/vz/template/iso/_v35.iso
OUT_USB=/var/lib/vz/template/iso/_v35_usb8g.img
M=/mnt/v35_chk; mkdir -p $M
umount $M 2>/dev/null || true; umount /mnt/v35_src /mnt/v35_p2 /mnt/v35_usb 2>/dev/null || true
rm -rf /root/v35_iso /root/v35_work
check() {
  local R="$1" O="$1/sources/\$OEM\$/\$1"
  grep -q 'V35-PostBootFinalize' "$O/Windows/Setup/Scripts/V30-AutoSetup.ps1"
  grep -q 'Lock-AutoLogger.ps1' "$O/Windows/Setup/Scripts/V35-PostBootFinalize.ps1"
  grep -q 'Revision Tool.lnk' "$O/Windows/Setup/Scripts/V35-PostBootFinalize.ps1"
  grep -q '$tcpGlobal' "$O/Program Files/CachyWin/Tune-NetworkHardware.ps1"
  test ! -e "$O/Windows/Setup/Scripts/V34-PostBootFinalize.ps1"
  test ! -e "$O/Windows/Setup/Scripts/V31-PostBootFinalize.ps1"
  test -f "$O/Program Files/CachyWin/Lock-AutoLogger.ps1"
  cmp "$A/tools/cachywin-control.exe" "$O/Program Files/CachyWin/cachywin-control.exe"
  ls -l "$R"/sources/install*.swm
  sha256sum "$R"/sources/install*.swm | cut -c1-16
  echo "LAYER_OK $2"
}
mount -o ro,loop "$OUT_ISO" $M; check $M iso9660; umount $M
P2=$(sgdisk -p "$OUT_ISO" | awk '$1=="2"{print $2}')
mount -o ro,loop,offset=$((P2*512)) "$OUT_ISO" $M; check $M part2; umount $M
ls -lh "$OUT_ISO" "$OUT_USB"
stat -c '%n %s' "$OUT_ISO" "$OUT_USB"
sha256sum "$OUT_ISO" "$OUT_USB"
df -h /var/lib/vz | tail -1
echo V35_VERIFY_DONE
