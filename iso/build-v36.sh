#!/bin/bash
# CachyWin v36 = _v35.iso (identico install.swm) + maintenance/self-heal/hardening + CachyWin Control v36 (GPUI)
set -euo pipefail

ISO_DIR="/var/lib/vz/template/iso"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
A="$REPO/iso/assets"
STAGE="/root/v36_iso"
WORK="/root/v36_work"
SRC_ISO="$ISO_DIR/_v35.iso"
SRC_USB="$ISO_DIR/_v35_usb8g.img"
OUT_ISO="$ISO_DIR/_v36.iso"
OUT_USB="$ISO_DIR/_v36_usb8g.img"
SRCMNT=/mnt/v36_src; USBMNT=/mnt/v36_usb; P2MNT=/mnt/v36_p2

cleanup() {
  umount "$USBMNT" 2>/dev/null || true
  [ -n "${LOOP:-}" ] && losetup -d "$LOOP" 2>/dev/null || true
  umount "$P2MNT" 2>/dev/null || true
  umount "$SRCMNT" 2>/dev/null || true
}
trap cleanup EXIT

echo "=== [0/5] Payload & syntax sanity ==="
for f in "$A/V36-AutoSetup.ps1" "$A/V36-PostBootFinalize.ps1" "$A/windows/CachyWin-Maintenance.ps1" "$A/windows/CachyWin-SelfHeal.ps1" \
         "$A/windows/CachyWin-MemoryProfile.ps1" "$A/windows/Tune-NetworkHardware.ps1" "$A/windows/Lock-AutoLogger.ps1" "$A/README-CachyWin-v36.txt" \
         "$A/CHANGELOG.md" "$A/tools/cachywin-control.exe" "$A/tools/CachyWin-Optimizer.exe" "$A/windows/CachyWin-FileAssoc.ps1" "$A/windows/CachyWin-AppConfig.ps1" \
         "$A/windows/CachyWin-WinRust.ps1" "$A/windows/CachyWin-DiskCompact.ps1" "$A/tools/cachywin-shell.exe" "$A/Installers/Apps/WinRust-0.8.9.exe" "$A/windows/appconfig/glazewm-config.yaml" "$A/windows/appconfig/zed-settings.json" "$A/windows/appconfig/wezterm.lua" \
         "$A/windows/appconfig/litexl-init.lua" "$A/windows/appconfig/helium-initial_preferences.json" "$A/windows/appconfig/everything.ini" "$A/windows/appconfig/powershell-profile.ps1"; do
  test -s "$f" || { echo "MISSING $f"; exit 1; }
done
sed -i 's/\r$//' "$A"/*.ps1 "$A/windows/"*.ps1 "$A/windows/"*.sh "$A"/*.txt "$A/CHANGELOG.md" 2>/dev/null || true
if command -v pwsh >/dev/null 2>&1; then
  for p in "$A/V36-AutoSetup.ps1" "$A/V36-PostBootFinalize.ps1" "$A/windows/CachyWin-Maintenance.ps1" "$A/windows/CachyWin-SelfHeal.ps1" "$A/windows/CachyWin-MemoryProfile.ps1" "$A/windows/CachyWin-FileAssoc.ps1" "$A/windows/CachyWin-AppConfig.ps1"; do
    pwsh -NoProfile -Command "\$e=\$null; [void][System.Management.Automation.Language.Parser]::ParseFile('$p',[ref]\$null,[ref]\$e); if(\$e.Count){ \$e | ForEach-Object { Write-Host \$_ }; exit 1 }" && echo "SYNTAX_OK $(basename "$p")"
  done
else
  echo "pwsh non disponibile su Proxmox: syntax check rimandato alla validazione locale"
fi
df -h /var/lib/vz

echo "=== [1/5] Stage _v35.iso (without install*.swm, graft-points at mkisofs time) ==="
rm -rf "$STAGE" "$WORK"
mkdir -p "$STAGE" "$WORK" "$SRCMNT" "$USBMNT" "$P2MNT"
mount -o ro,loop "$SRC_ISO" "$SRCMNT"
(cd "$SRCMNT" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
chmod -R u+w "$STAGE"
GRAFTS=()
for s in "$SRCMNT"/sources/install*.swm; do GRAFTS+=("sources/$(basename "$s")=$s"); done
echo "SWM grafts: ${GRAFTS[*]}"

echo "=== [2/5] Apply v36 payload ==="
apply_payload() {  # $1 = root that contains sources/
  local R="$1" O="$1/sources/\$OEM\$/\$1"
  local S="$O/Windows/Setup/Scripts" C="$O/Program Files/CachyWin"
  mkdir -p "$S" "$C/tools"
  # remove superseded finalizers / readmes
  rm -f "$S/V31-PostBootFinalize.ps1" "$S/V34-PostBootFinalize.ps1" "$S/V35-PostBootFinalize.ps1" \
        "$C/README-CachyWin-v34.txt" "$C/README-CachyWin-v35.txt" "$C/VramRamDisk-Manager.ps1" 2>/dev/null || true
  # v36 scripts (V30-AutoSetup.ps1 Ã¨ il nome invocato dall'unattend/FirstLogon)
  cp -f "$A/V36-AutoSetup.ps1"            "$S/V30-AutoSetup.ps1"
  cp -f "$A/V36-PostBootFinalize.ps1"     "$S/V36-PostBootFinalize.ps1"
  for f in CachyWin-Maintenance.ps1 CachyWin-SelfHeal.ps1 CachyWin-MemoryProfile.ps1 Tune-NetworkHardware.ps1 Tune-NvidiaGpu.ps1 \
           Lock-AutoLogger.ps1 Enable-IrqTuning.ps1 Enable-MsiMode.ps1 Toggle-MPO.ps1 Toggle-Printer.ps1 \
           Check-Hardware-UEFI.ps1 Setup-WSL2-Docker.sh CachyWin-Optimizer.cs cachywin_lgpo.txt CachyWin-FileAssoc.ps1 CachyWin-AppConfig.ps1 CachyWin-WinRust.ps1 CachyWin-DiskCompact.ps1; do
    cp -f "$A/windows/$f" "$C/$f"
  done
  # v38: Rust CachyWin-Optimizer (prebuilt from control/cachywin-optimizer); AutoSetup compiles the .cs only if missing
  cp -f "$A/tools/CachyWin-Optimizer.exe" "$C/CachyWin-Optimizer.exe"
  # v40: guarded session shell for the WinRust bar (prebuilt from control/cachywin-shell)
  cp -f "$A/tools/cachywin-shell.exe" "$C/cachywin-shell.exe"
  # v39: app config templates (Helium/Zed/WezTerm/Lite XL/GlazeWM) deployed by CachyWin-AppConfig.ps1
  rm -rf "$C/appconfig"; cp -a "$A/windows/appconfig" "$C/appconfig"
  cp -f "$A/README-CachyWin-v36.txt"     "$C/README-CachyWin-v36.txt"
  cp -f "$A/CHANGELOG.md"                "$C/Win11_LTSC_CachyWin_Changelog.md"
  cp -f "$A/tools/cachywin-control.exe"  "$C/cachywin-control.exe"
  # OEM folder (oem.ps1 + self-contained pkg/oem-provision.exe) replaces the base-ISO sources/oem copy
  # and oem.ps1 is staged into Windows\Setup\Scripts (the task armed by V36-AutoSetup runs $S/oem.ps1)
  if [ -d "$A/oem" ]; then

    mkdir -p "$R/sources"
    rm -rf "$R/sources/oem"
    cp -a "$A/oem" "$R/sources/oem"
    cp -f "$A/oem/oem.ps1" "$S/oem.ps1"
  fi
  # v36 final: NVIDIA Profile Inspector in bin + WSL2/Docker offline payload in Installers/WSL
  if [ -d "$A/windows/bin" ]; then mkdir -p "$C/bin"; cp -rf "$A/windows/bin/." "$C/bin/"; fi
  if [ -d "$A/Installers" ]; then mkdir -p "$R/sources/\$OEM\$/\$1/Installers"; cp -rf "$A/Installers/." "$R/sources/\$OEM\$/\$1/Installers/"; fi
  # any pre-existing legacy V35 readme variants
  rm -f "$C/README-CachyWin-v35.txt" 2>/dev/null || true
}
apply_payload "$STAGE"

echo "=== [3/5] Patch _v36_usb8g.img part1 + extract part2 ==="
cp -f "$SRC_USB" "$OUT_USB"
PART_START=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $2}')
PART_END=$(sgdisk -p "$OUT_USB" | awk '$1=="1"{print $3}')
PART_SECTORS=$((PART_END - PART_START + 1))
LOOP=$(losetup -f --show -o $((PART_START * 512)) --sizelimit $((PART_SECTORS * 512)) "$OUT_USB")
mount "$LOOP" "$USBMNT"
apply_payload "$USBMNT"
ls "$USBMNT/sources/\$OEM\$/\$1/Windows/Setup/Scripts/" "$USBMNT/sources/\$OEM\$/\$1/Program Files/CachyWin/" | head -50
sync; umount "$USBMNT"; losetup -d "$LOOP"; LOOP=""
dd if="$OUT_USB" of="$WORK/_v36_part2.img" bs=1M iflag=skip_bytes,count_bytes \
   skip=$((PART_START * 512)) count=$((PART_SECTORS * 512)) status=none
file "$WORK/_v36_part2.img"

echo "=== [4/5] Build _v36.iso ==="
xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/_v36_part2.img" \
  -appended_part_as_gpt -o "${OUT_ISO}.new" -graft-points "$STAGE" "${GRAFTS[@]}" && echo XOK
umount "$SRCMNT"
mv -f "${OUT_ISO}.new" "$OUT_ISO"
rm -rf "$WORK" "$STAGE"

echo "=== [5/5] Verify both layers ==="
trap - EXIT
bash "$REPO/iso/verify-v36.sh"
echo "V36_BUILD_DONE"
