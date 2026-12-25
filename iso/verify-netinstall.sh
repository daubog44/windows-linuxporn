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
  test ! -e "$R/sources/oem" || die "$L: sources/oem presente"
  test ! -e "$O/Windows/Setup/Scripts/oem.ps1" || die "$L: oem.ps1 presente"
  cmp "$O/Windows/Setup/Scripts/V30-AutoSetup.ps1" <(sed 's/\r$//' "$A/V36-AutoSetup.ps1")
  cmp "$O/Windows/Setup/Scripts/V36-PostBootFinalize.ps1" <(sed 's/\r$//' "$A/V36-PostBootFinalize.ps1")
  cmp "$O/Program Files/CachyWin/cachywin-control.exe" "$A/tools/cachywin-control.exe"
  cmp "$R/sources/netinstall/mirror.txt" "$N/mirror.txt"
  for f in bootmgr.efi efi/boot/bootx64.efi sources/setup.exe; do test -s "$R/$f" || die "$L: manca $f"; done
  rm -rf "$W/oem"
  wimlib-imagex extract "$R/sources/boot.wim" 2 /sources/oem --dest-dir="$W" --no-acls >/dev/null
  cmp "$W/oem/run.cmd" "$N/run.cmd"; cmp "$W/oem/cachywin-netget.exe" "$N/cachywin-netget.exe"
  cmp "$W/oem/prep.cmd" "$A/oem/prep.cmd"
  test ! -e "$W/oem/pkg" || die "$L: pkg in boot.wim"
  ! wimlib-imagex dir "$R/sources/boot.wim" 2 | grep -qiE 'MAS_AIO|_Activation|oem-provision' || die "$L: strumenti di attivazione in boot.wim"
  ! grep -q 'oem\\oem\.ps1' "$W/oem/tpl_3.part" || die "$L: tpl_3 richiama oem.ps1"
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
assert any(f["path"] == "install.swm" for f in files)
print(f"MIRROR_OK firma valida, {len(files)} file, {sum(f['size'] for f in files)} byte")
PY
stat -c '%n %s' "$OUT_ISO" "$OUT_USB"
sha256sum "$OUT_ISO" "$OUT_USB" "$MIRROR/manifest.json"
echo NETINSTALL_VERIFY_DONE
