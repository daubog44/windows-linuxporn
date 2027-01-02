#!/bin/bash
# CachyWin v36 = _v35.iso (identico install.swm) + maintenance/self-heal/hardening + Orbit (GPUI) + app del catalogo offline (v42)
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
APPS_CACHE="${APPS_CACHE:-/root/cachywin-apps}"; export APPS_CACHE   # v42: riempita da scripts/fetch-apps.sh
source "$REPO/iso/driver-pack.sh"   # v47: driver pack e Intel VMD in WinPE
REL_APPS='sources/$OEM$/$1/Installers/Apps'
# v45: l'efisys_noprompt.bin di _v35 e' shim+GRUB (avvia da USB/FAT32 ma NON da CD El Torito). Per la ISO9660
# pulita (ISO_APPEND=0, avviata come CD) serve il cdboot Microsoft originale, preso dalla ISO base MicroWin.
EFISYS_ISO="${EFISYS_ISO:-$ISO_DIR/Win11_IoT_LTSC_2024_MicroWin_ReviOS.iso}"
EFISYS_SHA=bc1df11a9148b4e3b60b32095ca3dc5d400ca0d16e2b43d3a8a0282a9e66c4d5
SRCMNT=/mnt/v36_src; USBMNT=/mnt/v36_usb; P2MNT=/mnt/v36_p2; EFIMNT=/mnt/v36_efi

cleanup() {
  umount "$USBMNT" 2>/dev/null || true
  [ -n "${LOOP:-}" ] && losetup -d "$LOOP" 2>/dev/null || true
  umount "$P2MNT" 2>/dev/null || true
  umount "$EFIMNT" 2>/dev/null || true
  umount "$SRCMNT" 2>/dev/null || true
}
trap cleanup EXIT

echo "=== [0/5] Payload & syntax sanity ==="
for f in "$A/V36-AutoSetup.ps1" "$A/V36-PostBootFinalize.ps1" "$A/windows/CachyWin-Maintenance.ps1" "$A/windows/CachyWin-SelfHeal.ps1" \
         "$A/windows/CachyWin-MemoryProfile.ps1" "$A/windows/Tune-NetworkHardware.ps1" "$A/windows/Lock-AutoLogger.ps1" "$A/README-CachyWin-v36.txt" \
         "$A/CHANGELOG.md" "$A/tools/orbit.exe" "$A/tools/cachywin-control.exe" "$A/tools/CachyWin-Optimizer.exe" "$A/windows/CachyWin-FileAssoc.ps1" "$A/windows/CachyWin-AppConfig.ps1" \
         "$A/windows/CachyWin-WinRust.ps1" "$A/windows/CachyWin-DiskCompact.ps1" "$A/windows/CachyWin-AppStore.ps1" "$A/windows/CachyWin-Backup.ps1" "$A/windows/CachyWin-WebLink.ps1" "$A/windows/appstore-catalog.json" "$A/windows/components.json" "$A/tools/cachywin-shell.exe" "$A/tools/cachywin-helium.exe" "$A/windows/CachyWin-Helium.ps1" "$A/windows/CachyWin-PrintToPdf.ps1" "$A/windows/appconfig/helium-channel.json" "$A/windows/appconfig/helium-tab-sleeper/manifest.json" "$A/windows/appconfig/helium-tab-sleeper/sleeper.js" "$A/Installers/Apps/WinRust-0.8.9.exe" "$A/windows/appconfig/glazewm-config.yaml" "$A/windows/appconfig/zed-settings.json" "$A/windows/appconfig/wezterm.lua" \
         "$A/windows/CachyWin-Smooth.ps1" "$A/windows/CachyWin-Theme.ps1" "$A/windows/CachyWin-GpuVulkan.ps1" "$A/windows/CachyWin-Firewall.ps1" "$A/windows/CachyWin-Scoop.ps1" "$A/windows/CachyWin-SystemSlim.ps1" "$A/windows/CachyWin-System32Audit.ps1" "$A/windows/scoop/scoop-core.zip" "$A/windows/CachyWin-Dotfiles.ps1" "$A/windows/appconfig/files.json" "$A/windows/appconfig/claude/settings.json" "$A/windows/appconfig/claude/CLAUDE.md" "$A/windows/themes/fluent-vetro.json" "$A/windows/appconfig/smooth-config.toml" "$A/windows/appconfig/starship.toml" \
         "$A/windows/appconfig/rustyfiles-settings.toml" "$A/windows/appconfig/filee-settings.json" "$A/windows/appconfig/text-grab-user.config" \
         "$A/windows/appconfig/helium-initial_preferences.json" "$A/windows/appconfig/powershell-profile.ps1" "$A/windows/bin/aria2c.exe"; do
  test -s "$f" || { echo "MISSING $f"; exit 1; }
done
# v45: aria2c dev'essere il binario ufficiale 1.37.0 win-64bit (verifica SHA-256)
echo "be2099c214f63a3cb4954b09a0becd6e2e34660b886d4c898d260febfe9d70c2  $A/windows/bin/aria2c.exe" | sha256sum -c - || { echo "ERRORE: aria2c.exe non e' il binario ufficiale atteso"; exit 1; }
sed -i 's/\r$//' "$A"/*.ps1 "$A/windows/"*.ps1 "$A/windows/"*.sh "$A"/*.txt "$A/CHANGELOG.md" 2>/dev/null || true
# v41: components.json (indice dell'updater) deve descrivere esattamente i file spediti
bash "$REPO/scripts/update-publish.sh" index --check
# v42: Orbit e' l'eseguibile, cachywin-control.exe la copia di compatibilita' (stesso file)
cmp "$A/tools/orbit.exe" "$A/tools/cachywin-control.exe"
# v42: le app offline (~2 GB) non stanno in git: arrivano dalla cache, ognuna con lo SHA-256 del catalogo
bash "$REPO/scripts/fetch-apps.sh"
# v47: driver aggiuntivi dal Microsoft Update Catalog, ognuno con lo SHA-256 di iso/drivers-pack.json
bash "$REPO/scripts/fetch-drivers.sh"
mapfile -t APP_FILES < <(bash "$REPO/scripts/fetch-apps.sh" --list)
[ "${#APP_FILES[@]}" -gt 0 ] || { echo "ERRORE: nessuna app nel catalogo"; exit 1; }
if command -v pwsh >/dev/null 2>&1; then
  for p in "$A/V36-AutoSetup.ps1" "$A/V36-PostBootFinalize.ps1" "$A/windows/CachyWin-Maintenance.ps1" "$A/windows/CachyWin-SelfHeal.ps1" "$A/windows/CachyWin-MemoryProfile.ps1" "$A/windows/CachyWin-SystemSlim.ps1" "$A/windows/CachyWin-FileAssoc.ps1" "$A/windows/CachyWin-AppConfig.ps1"; do
    pwsh -NoProfile -Command "\$e=\$null; [void][System.Management.Automation.Language.Parser]::ParseFile('$p',[ref]\$null,[ref]\$e); if(\$e.Count){ \$e | ForEach-Object { Write-Host \$_ }; exit 1 }" && echo "SYNTAX_OK $(basename "$p")"
  done
else
  echo "pwsh non disponibile su Proxmox: syntax check rimandato alla validazione locale"
fi
df -h /var/lib/vz
# Picco su disco: FAT32 di lavoro + immagine USB (~8,7 GB l'una) + ISO (~17 GB) + stage. Meglio fermarsi qui che a meta'.
NEED_GB="${NEED_GB:-38}"; FREE_GB=$(df -BG --output=avail "$ISO_DIR" | tail -1 | tr -dc 0-9)
[ "$FREE_GB" -ge "$NEED_GB" ] || { echo "ERRORE: servono ~${NEED_GB} GB liberi in $ISO_DIR, ce ne sono ${FREE_GB}. Togliere ISO vecchie aggiornando releases/manifest.json (regola 5)."; exit 1; }

echo "=== [1/5] Stage _v35.iso (without install*.swm, graft-points at mkisofs time) ==="
rm -rf "$STAGE" "$WORK"
mkdir -p "$STAGE" "$WORK" "$SRCMNT" "$USBMNT" "$P2MNT"
mount -o ro,loop "$SRC_ISO" "$SRCMNT"
(cd "$SRCMNT" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
chmod -R u+w "$STAGE"
# v45: immagine di sistema = install.esd solid (LZMS) se ESD_FILE e' impostato, altrimenti install*.swm (LZX split).
# L'ESD universale (~2,3 GB) sostituisce lo split ~5,5 GB: ISO/raw piu' leggere. Setup legge install.esd via /IMAGE/INDEX=1.
GRAFTS=()
if [ -n "${ESD_FILE:-}" ]; then
  [ -f "$ESD_FILE" ] || { echo "ERRORE: ESD_FILE=$ESD_FILE non esiste"; exit 1; }
  GRAFTS+=("sources/install.esd=$ESD_FILE")
  echo "Windows image: install.esd (solid LZMS) <- $ESD_FILE ($(numfmt --to=iec "$(stat -c%s "$ESD_FILE")" 2>/dev/null))"
else
  for s in "$SRCMNT"/sources/install*.swm; do GRAFTS+=("sources/$(basename "$s")=$s"); done
  echo "SWM grafts: ${GRAFTS[*]}"
fi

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
           Check-Hardware-UEFI.ps1 Setup-WSL2-Docker.sh CachyWin-Optimizer.cs cachywin_lgpo.txt CachyWin-FileAssoc.ps1 CachyWin-AppConfig.ps1 CachyWin-WinRust.ps1 CachyWin-DiskCompact.ps1 \
           CachyWin-AppStore.ps1 CachyWin-Backup.ps1 CachyWin-WebLink.ps1 CachyWin-Smooth.ps1 CachyWin-Theme.ps1 CachyWin-Dotfiles.ps1 CachyWin-GpuVulkan.ps1 CachyWin-Firewall.ps1 CachyWin-Scoop.ps1 CachyWin-SystemSlim.ps1 CachyWin-System32Audit.ps1 CachyWin-WSearch.ps1 CachyWin-Drivers.ps1 CachyWin-Helium.ps1 CachyWin-PrintToPdf.ps1 appstore-catalog.json components.json; do
    cp -f "$A/windows/$f" "$C/$f"
  done
  # v45: bundle Scoop offline (core + bucket main/extras) estratto da CachyWin-Scoop.ps1 al primo accesso
  rm -rf "$C/scoop"; cp -a "$A/windows/scoop" "$C/scoop"
  # v38: Rust CachyWin-Optimizer (prebuilt from control/cachywin-optimizer); AutoSetup compiles the .cs only if missing
  cp -f "$A/tools/CachyWin-Optimizer.exe" "$C/CachyWin-Optimizer.exe"
  # v40: guarded session shell for the WinRust bar (prebuilt from control/cachywin-shell)
  cp -f "$A/tools/cachywin-shell.exe" "$C/cachywin-shell.exe"
  # v48: avvio di Helium con i flag per la memoria (control/cachywin-helium)
  cp -f "$A/tools/cachywin-helium.exe" "$C/cachywin-helium.exe"
  # v39: app config templates (Helium/Zed/WezTerm/GlazeWM; v42: Smooth/Starship/RustyFiles/Filee/Text-Grab) deployed by CachyWin-AppConfig.ps1
  rm -rf "$C/appconfig"; cp -a "$A/windows/appconfig" "$C/appconfig"
  # v42: temi e sfondi (CachyWin-Theme.ps1)
  rm -rf "$C/themes" "$C/wallpapers"; cp -a "$A/windows/themes" "$C/themes"; cp -a "$A/windows/wallpapers" "$C/wallpapers"
  cp -f "$A/README-CachyWin-v36.txt"     "$C/README-CachyWin-v36.txt"
  cp -f "$A/CHANGELOG.md"                "$C/Win11_LTSC_CachyWin_Changelog.md"
  cp -f "$A/tools/orbit.exe"             "$C/orbit.exe"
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
  # v42: sostituiti dalle app del catalogo (NanaZip, WSearch/rust-search, RustyFiles 1.3.4, Screenbox)
  local I="$R/sources/\$OEM\$/\$1/Installers"
  rm -rf "$I/DevTools/7zip.msi" "$I/DevTools/Everything.msi" "$I/DevTools/RustyFiles" "$I"/Apps/MPC-HC.*.exe "$I"/Apps/lite-xl-*.zip
  driver_pack_apply "$R"
  driver_pack_bootwim "$R/sources/boot.wim"
  # any pre-existing legacy V35 readme variants
  rm -f "$C/README-CachyWin-v35.txt" 2>/dev/null || true
}
apply_payload "$STAGE"
# nel layer ISO9660 le app entrano come graft (nessuna copia in $STAGE); nel layer FAT32 vengono copiate sotto
for f in "${APP_FILES[@]}"; do GRAFTS+=("$REL_APPS/$f=$APPS_CACHE/$f"); done

echo "=== [3/5] Rebuild _v36_usb8g.img FAT32 (dimensionata su contenuto+payload) + part2 ==="
# La FAT32 e' anche la sorgente della partizione appesa alla ISO (part2): se il payload non ci sta si rompono ENTRAMBI i
# layer. Dalla v42 la dimensione si calcola sui file veri (union di FAT sorgente, stage e app, arrotondati al cluster)
# invece di un margine fisso. Layout di boot come _v35 (GPT puro, part1 start 2048, tipo 0700): avvio UEFI invariato.
# Con le app offline l'immagine e' ~8,7 GB: serve una chiavetta da 16 GB (il nome _usb8g resta per continuita').
fat_size() {  # $1 = FAT sorgente montata, $2 = stage, $3 = cartella app, $4 = (opz) install.esd che sostituisce install*.swm
  python3 -I - "$@" <<'PY'
import os, sys
args = sys.argv[1:]
base, stage, apps = args[0:3]
esd = args[3] if len(args) > 3 else ""
sizes = {}
def add(root, prefix=""):
    for d, dirs, names in os.walk(root):
        for n in dirs + names:
            p = os.path.join(d, n)
            rel = (prefix + os.path.relpath(p, root)).lower()
            if esd and rel.startswith("sources/install") and rel.endswith(".swm"):
                continue   # install*.swm sostituito dall'install.esd
            sizes[rel] = os.path.getsize(p) if os.path.isfile(p) else 1
add(base); add(stage); add(apps, "sources/$OEM$/$1/Installers/Apps/")
if esd:
    sizes["sources/install.esd"] = os.path.getsize(esd)
cluster = 32768
used = sum(-(-s // cluster) * cluster for s in sizes.values())
big = [k for k, s in sizes.items() if s >= 1 << 32]
if big:
    sys.exit(f"file oltre 4 GiB, impossibili in FAT32: {big}")
print(((used + 128 * 1048576) // 1048576 + 1) * 1048576)   # 128 MiB: tabelle FAT + margine
PY
}
SRC_P1S=$(sgdisk -p "$SRC_USB" | awk '$1=="1"{print $2}')
SRC_P1E=$(sgdisk -p "$SRC_USB" | awk '$1=="1"{print $3}')
SRC_P1N=$((SRC_P1E - SRC_P1S + 1))
SL=$(losetup -f --show -r -o $((SRC_P1S*512)) --sizelimit $((SRC_P1N*512)) "$SRC_USB")
mount -o ro "$SL" "$P2MNT"
FATSZ=$(fat_size "$P2MNT" "$STAGE" "$APPS_CACHE" "${ESD_FILE:-}")
echo "FAT32 USB: ${FATSZ}B ($(numfmt --to=iec "$FATSZ" 2>/dev/null))"
truncate -s "$FATSZ" "$WORK/_v36_part2.img"
mkfs.vfat -F32 -n WIN11U "$WORK/_v36_part2.img" >/dev/null
LOOP=$(losetup -f --show "$WORK/_v36_part2.img"); mount "$LOOP" "$USBMNT"
if [ -n "${ESD_FILE:-}" ]; then
  (cd "$P2MNT" && tar --exclude='./sources/install*.swm' -cf - .) | (cd "$USBMNT" && tar -xf -)   # file di boot da _v35, senza swm
  cp -f "$ESD_FILE" "$USBMNT/sources/install.esd"                                                  # immagine di sistema = ESD solido
else
  (cd "$P2MNT" && tar -cf - .) | (cd "$USBMNT" && tar -xf -)   # file di boot + install.swm da _v35
fi
umount "$P2MNT"; losetup -d "$SL"
apply_payload "$USBMNT"                                       # sovrascrive/aggiunge il payload
mkdir -p "$USBMNT/$REL_APPS"
(cd "$APPS_CACHE" && tar -cf - -- "${APP_FILES[@]}") | (cd "$USBMNT/$REL_APPS" && tar --no-same-owner -xf -)
ls "$USBMNT/sources/\$OEM\$/\$1/Windows/Setup/Scripts/" "$USBMNT/sources/\$OEM\$/\$1/Program Files/CachyWin/" | head -50
df -h "$USBMNT" | tail -1
sync; umount "$USBMNT"; losetup -d "$LOOP"; LOOP=""
file "$WORK/_v36_part2.img"

# USB img standalone: GPT puro con la FAT32 ricostruita come partizione 1 (stesso layout di _v35/golden)
USBSZ=$(( FATSZ + 3*1048576 ))
rm -f "$OUT_USB"; truncate -s "$USBSZ" "$OUT_USB"
sgdisk -Z "$OUT_USB" >/dev/null 2>&1 || true
sgdisk -a 2048 -n 1:2048:0 -t 1:0700 -c 1:WIN11U "$OUT_USB" >/dev/null
dd if="$WORK/_v36_part2.img" of="$OUT_USB" bs=1M seek=1 conv=notrunc status=none

# v45: ISO_APPEND controlla se la FAT32 viene APPESA alla ISO (doppio payload, ~17 GB) o no.
#   ISO_APPEND=1 (default, storico): ISO ibrida ISO9660 + partizione FAT32 appesa (avviabile da chiavetta con dd).
#   ISO_APPEND=0 (v45, immagini leggere): ISO9660 "pulita" senza FAT32 appesa (~8,6 GB, per VM/DVD/Ventoy/Rufus);
#     l'immagine per chiavetta e' il file raw _v36_usb8g.img (GPT+FAT32, payload unico). Niente doppio payload.
# Entrambe avviano UEFI via El Torito (efisys_noprompt.bin) e BIOS via etfsboot.com, come le ISO Windows ufficiali.
ISO_APPEND="${ISO_APPEND:-1}"
echo "=== [4/5] Build _v36.iso (ISO_APPEND=$ISO_APPEND) ==="
# v45: per la ISO9660 pulita (CD/El Torito) sostituisci l'efisys shim+GRUB di _v35 col cdboot Microsoft
# originale (dalla ISO base MicroWin). Non tocca la FAT32 della raw (avvia dal suo \EFI\BOOT\bootx64.efi).
if [ "$ISO_APPEND" = "0" ]; then
  mkdir -p "$EFIMNT"; mount -o ro,loop "$EFISYS_ISO" "$EFIMNT"
  cp -f "$EFIMNT/efi/microsoft/boot/efisys_noprompt.bin" "$STAGE/efi/microsoft/boot/efisys_noprompt.bin"
  umount "$EFIMNT"; chmod u+w "$STAGE/efi/microsoft/boot/efisys_noprompt.bin"
  echo "$EFISYS_SHA  $STAGE/efi/microsoft/boot/efisys_noprompt.bin" | sha256sum -c --quiet
  echo "efisys_noprompt.bin -> cdboot Microsoft (El Torito CD boot)"
fi
XARGS=(-as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot)
if [ "$ISO_APPEND" = "1" ]; then
  XARGS+=(-isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin
    -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/_v36_part2.img" -appended_part_as_gpt)
fi
XARGS+=(-o "${OUT_ISO}.new" -graft-points "$STAGE" "${GRAFTS[@]}")
xorriso "${XARGS[@]}" && echo XOK
umount "$SRCMNT"
mv -f "${OUT_ISO}.new" "$OUT_ISO"
# v45: con payload unico la chiavetta e' il file raw .img; lo si pubblica come _v36.img (variante `raw`)
if [ "$ISO_APPEND" = "0" ]; then cp -f --reflink=auto "$OUT_USB" "${OUT_ISO%.iso}.img" 2>/dev/null || cp -f "$OUT_USB" "${OUT_ISO%.iso}.img"; fi
rm -rf "$WORK" "$STAGE"

echo "=== [5/5] Verify ==="
trap - EXIT
bash "$REPO/iso/verify-v36.sh"
echo "V36_BUILD_DONE"
