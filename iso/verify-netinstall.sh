#!/bin/bash
# Verifica ISO + USB netinstall e mirror (firma, hash di ogni blob, contenuto dei due supporti).
set -euo pipefail
VER="${VER:-v39}"; ISO_DIR=/var/lib/vz/template/iso
REPO="$(cd "$(dirname "$0")/.." && pwd)"; A="$REPO/iso/assets"; N="$REPO/iso/netinstall"
OUT_ISO="${OUT_ISO:-$ISO_DIR/_${VER}_net.iso}"; OUT_USB="${OUT_USB:-$ISO_DIR/_${VER}_net_usb.img}"
MIRROR="${MIRROR:-/var/lib/vz/netinstall/$VER}"
W=$(mktemp -d /root/netverify.XXXXXX); mkdir "$W/m"
trap 'umount "$W/m" 2>/dev/null || true; mountpoint -q "$W/m" || rm -rf --one-file-system "$W"' EXIT
die() { echo "FAIL: $*"; exit 1; }
check() {
  local R="$W/m" L="$1"; local O="$R/sources/\$OEM\$/\$1"
  ls "$R"/sources/install.* 2>/dev/null | grep . && die "$L: immagine Windows nel supporto"
  for d in Installers ReviOS Drivers_Extra; do test ! -e "$O/$d" || die "$L: $d nel supporto"; done
  # Helper di licenza offline del proprietario presente come nella ISO offline (oem.ps1 + pkg/oem-provision.exe,
  # byte-identico per la regola 10); al deploy run.cmd lo ricopia su CWNET e il FirstLogon lo esegue -> LicenseStatus=1.
  test -s "$R/sources/oem/pkg/oem-provision.exe" || die "$L: manca sources/oem/pkg (helper di licenza)"
  cmp "$R/sources/oem/pkg/oem-provision.exe" "$A/oem/pkg/oem-provision.exe" || die "$L: oem-provision.exe diverso dal repo"
  cmp "$R/sources/oem/oem.ps1" "$A/oem/oem.ps1" || die "$L: oem.ps1 (sources/oem) diverso dal repo"
  cmp "$O/Windows/Setup/Scripts/oem.ps1" "$A/oem/oem.ps1" || die "$L: oem.ps1 (Scripts) diverso dal repo"
  cmp "$O/Windows/Setup/Scripts/V30-AutoSetup.ps1" <(sed 's/\r$//' "$A/V36-AutoSetup.ps1")
  cmp "$O/Windows/Setup/Scripts/V36-PostBootFinalize.ps1" <(sed 's/\r$//' "$A/V36-PostBootFinalize.ps1")
  for f in orbit cachywin-control; do cmp "$O/Program Files/CachyWin/$f.exe" "$A/tools/$f.exe"; done
  cmp "$R/sources/netinstall/mirror.txt" "$N/mirror.txt"
  for f in bootmgr.efi efi/boot/bootx64.efi sources/setup.exe; do test -s "$R/$f" || die "$L: manca $f"; done
  rm -rf "$W/oem"
  wimlib-imagex extract "$R/sources/boot.wim" 2 /sources/oem --dest-dir="$W" --no-acls >/dev/null
  cmp "$W/oem/run.cmd" "$N/run.cmd"; cmp "$W/oem/cachywin-netget.exe" "$N/cachywin-netget.exe"
  cmp "$W/oem/prep.cmd" "$A/oem/prep.cmd"
  # L'helper sta su sources/oem del supporto (ricopiato su CWNET), NON dentro boot.wim: la WinPE resta snella.
  test ! -e "$W/oem/pkg" || die "$L: pkg in boot.wim"
  ! wimlib-imagex dir "$R/sources/boot.wim" 2 | grep -qiE 'oem-provision' || die "$L: helper di licenza dentro boot.wim (atteso su sources/oem)"
  # Il comando FirstLogon "OEM provisioning" DEVE restare in tpl_3.part (esegue sources\oem\oem.ps1 da CWNET).
  grep -q 'oem\\oem\.ps1' "$W/oem/tpl_3.part" || die "$L: tpl_3 non richiama oem.ps1"
  cp "$W/oem/netinstall.pub" "$W/pub.$L"
  echo "LAYER_OK $L"
}
mount -o ro,loop "$OUT_ISO" "$W/m"; check iso; umount "$W/m"
mount -o ro,loop,offset=$((2048*512)) "$OUT_USB" "$W/m"; check usb; umount "$W/m"
cmp "$W/pub.iso" "$W/pub.usb"
python3 - "$MIRROR" "$W/pub.iso" <<'PY'
import hashlib, json, os, sys
from concurrent.futures import ThreadPoolExecutor
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
m, pub = sys.argv[1:]
body = open(m + "/manifest.json", "rb").read()
Ed25519PublicKey.from_public_bytes(bytes.fromhex(open(pub).read().strip())).verify(bytes.fromhex(open(m + "/manifest.sig").read()), body)
files = json.loads(body)["files"]
def ok(f):
    p = f"{m}/blobs/{f['sha256']}"
    return os.path.getsize(p) == f["size"] and hashlib.file_digest(open(p, "rb"), "sha256").hexdigest() == f["sha256"]
with ThreadPoolExecutor(4) as ex: assert all(ex.map(ok, files)), "blob corrotto"
assert any(f["path"] in ("install.swm", "install.esd") for f in files)
print(f"MIRROR_OK firma valida, {len(files)} file, {sum(f['size'] for f in files)} byte")
PY
stat -c '%n %s' "$OUT_ISO" "$OUT_USB"
sha256sum "$OUT_ISO" "$OUT_USB" "$MIRROR/manifest.json"
echo NETINSTALL_VERIFY_DONE
