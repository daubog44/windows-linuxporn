#!/bin/bash
# CachyWin NETINSTALL: ISO piccola + immagine USB + mirror firmato, ricavati dalla ISO offline.
#   SRC_ISO   ISO offline di partenza (default _v39.iso, solo lettura)
#   Uscite:   _v39_net.iso, _v39_net_usb.img, $NET_MIRROR_ROOT/v39/{manifest.json,manifest.sig,blobs/}
# install.swm, Installers, ReviOS e Drivers_Extra vanno nel mirror; tutto il resto nella ISO. La ISO non contiene la copia
# FAT32 (partizione appesa): per le chiavette UEFI c'e' l'immagine USB separata.
# La variante include l'helper di licenza offline del proprietario come la ISO offline: sources/oem (oem.ps1 + pkg,
# 90 KB) resta sul supporto e viene ricopiato sulla partizione CWNET insieme a Setup; l'esito atteso e' LicenseStatus=1.
set -euo pipefail
VER="${VER:-v39}"
ISO_DIR=/var/lib/vz/template/iso
REPO="$(cd "$(dirname "$0")/.." && pwd)"
A="$REPO/iso/assets"; N="$REPO/iso/netinstall"
SRC_ISO="${SRC_ISO:-$ISO_DIR/_${VER}.iso}"
OUT_ISO="${OUT_ISO:-$ISO_DIR/_${VER}_net.iso}"
OUT_USB="${OUT_USB:-$ISO_DIR/_${VER}_net_usb.img}"
MIRROR="${NET_MIRROR_ROOT:-/var/lib/vz/netinstall}/$VER"
EFISYS_ISO="${EFISYS_ISO:-$ISO_DIR/Win11_IoT_LTSC_2024_MicroWin_ReviOS.iso}"
KEY="${NET_KEY:-/root/cachywin-keys/netinstall_ed25519.pem}"
exec 9>/run/lock/cachywin-netbuild.lock
flock -n 9 || { echo "ERRORE: un'altra build netinstall e' in corso"; exit 1; }
WORK=$(mktemp -d /root/netbuild.XXXXXX); SRC="$WORK/src"; STAGE="$WORK/stage"; OEM="$WORK/oem"; LOOP=""
cleanup() {
  umount "$WORK/usb" "$WORK/efi" 2>/dev/null || true
  [ -n "$LOOP" ] && losetup -d "$LOOP" 2>/dev/null || true
  if umount "$SRC" 2>/dev/null || ! mountpoint -q "$SRC"; then rm -rf --one-file-system "$WORK"; fi
}
trap cleanup EXIT
T0=$SECONDS; step() { echo "=== [$((SECONDS-T0))s] $* ==="; }

step "Chiave di firma (resta sull'host, mai in repo/ISO)"
if [ ! -f "$KEY" ]; then
  install -d -m 0700 "$(dirname "$KEY")"
  (umask 077; openssl genpkey -algorithm ed25519 -out "$KEY")
fi
PUB=$(openssl pkey -in "$KEY" -pubout -outform DER | tail -c 32 | od -An -tx1 | tr -d ' \n')

step "Stage da $SRC_ISO"
mkdir -p "$SRC" "$STAGE" "$OEM" "$WORK/usb"
mount -o ro,loop "$SRC_ISO" "$SRC"
O='sources/$OEM$/$1'
# sources/oem (oem.ps1 + pkg/oem-provision.exe, 90 KB) resta sul supporto: e' l'helper di licenza offline del
# proprietario, identico alla ISO offline. Al deploy run.cmd lo ricopia su CWNET con il resto di sources (robocopy),
# e il comando FirstLogon lo esegue dalla stessa unita' di install.swm (la CWNET) -> LicenseStatus=1.
tar -C "$SRC" --exclude='./sources/install*.swm' --exclude='./sources/install.esd' --exclude="./$O/Installers" \
    --exclude="./$O/ReviOS" --exclude="./$O/Drivers_Extra" \
    --exclude='./boot.catalog' -cf - . | tar -C "$STAGE" -xf -
chmod -R u+w "$STAGE"
# Il noprompt delle ISO v35+ contiene shim+GRUB del Proxmox: va bene su FAT32 (USB) ma da CD non trova
# la configurazione. Per El Torito serve l'originale Microsoft (cdboot), preso dalla ISO base.
mkdir "$WORK/efi"; mount -o ro,loop "$EFISYS_ISO" "$WORK/efi"
cp "$WORK/efi/efi/microsoft/boot/efisys_noprompt.bin" "$STAGE/efi/microsoft/boot/efisys_noprompt.bin"
umount "$WORK/efi"; chmod u+w "$STAGE/efi/microsoft/boot/efisys_noprompt.bin"
echo "bc1df11a9148b4e3b60b32095ca3dc5d400ca0d16e2b43d3a8a0282a9e66c4d5  $STAGE/efi/microsoft/boot/efisys_noprompt.bin" | sha256sum -c --quiet
S="$STAGE/$O/Windows/Setup/Scripts"
# oem.ps1 resta in Windows\Setup\Scripts (ScriptDst del retry OemActivatePostReboot), come la ISO offline.
cp "$A/V36-AutoSetup.ps1" "$S/V30-AutoSetup.ps1"
cp "$A/V36-PostBootFinalize.ps1" "$S/V36-PostBootFinalize.ps1"
sed -i 's/\r$//' "$S/V30-AutoSetup.ps1" "$S/V36-PostBootFinalize.ps1"
mkdir -p "$STAGE/sources/netinstall"
# Il mirror e' versionato (.../vNN): la versione nell'URL DEVE combaciare con questa build, altrimenti
# netget scarica il manifest di un'altra versione (p.es. la v45 non ha Heronite -> l'app manca). Qui si
# riscrive sempre l'ultimo segmento /vNN degli URL http:// a $VER, cosi' il template non resta indietro.
sed -E "s#(http://[^[:space:]]+)/v[0-9]+#\1/$VER#g" "$N/mirror.txt" > "$STAGE/sources/netinstall/mirror.txt"
grep -q "/$VER\b" "$STAGE/sources/netinstall/mirror.txt" || { echo "ERRORE: mirror.txt senza URL /$VER dopo il template"; exit 1; }

step "boot.wim: launcher netinstall al posto di /sources/oem"
# tpl_3.part copiato invariato: il comando FirstLogon "OEM provisioning" esegue sources\oem\oem.ps1 dalla stessa
# unita' di install.swm. Al deploy netinstall quell'unita' e' la CWNET, dove run.cmd ha ricopiato sources/oem (helper).
cp "$A/oem/prep.cmd" "$A/oem/tpl_1.part" "$A/oem/tpl_2.part" "$A/oem/tpl_3.part" "$N/run.cmd" "$N/cachywin-netget.exe" "$OEM/"
echo "$PUB" > "$OEM/netinstall.pub"
{ cat "$OEM/tpl_1.part"; printf 0; cat "$OEM/tpl_2.part"; printf 3; cat "$OEM/tpl_3.part"; } > "$WORK/unattend.xml"
python3 -c 'import sys,xml.dom.minidom as m; m.parse(sys.argv[1])' "$WORK/unattend.xml"
wimlib-imagex update "$STAGE/sources/boot.wim" 2 --rebuild >/dev/null <<EOF
delete --recursive --force /sources/oem
add '$OEM' /sources/oem
EOF

# tpl_1.part (DriverPaths) e prep.cmd usano X:\drivers: arriva dalla ISO sorgente v47, che ha anche il driver pack per il mirror
wimlib-imagex dir "$STAGE/sources/boot.wim" 2 --path=/drivers | grep -q iaStorVD.inf || { echo "ERRORE: $SRC_ISO senza Intel VMD in boot.wim"; exit 1; }

step "Mirror: blob + manifest firmato"
mkdir -p "$MIRROR/blobs"; chmod 755 "$(dirname "$MIRROR")" "$MIRROR" "$MIRROR/blobs"
python3 - "$SRC/sources" "$MIRROR" "$VER" "$(git -C "$REPO" rev-parse --short HEAD)" <<'PY'
import hashlib, json, os, shutil, sys
from concurrent.futures import ThreadPoolExecutor
src, out, ver, commit = sys.argv[1:]
paths = [f for f in sorted(os.listdir(src)) if f.startswith("install") and (f.endswith(".swm") or f.endswith(".esd"))]
for top in ("Installers", "ReviOS", "Drivers_Extra"):
    for d, _, fs in os.walk(os.path.join(src, "$OEM$/$1", top)):
        paths += [os.path.relpath(os.path.join(d, f), src) for f in sorted(fs)]
def one(p):
    s = os.path.join(src, p)
    h = hashlib.file_digest(open(s, "rb"), "sha256").hexdigest()
    b = os.path.join(out, "blobs", h)
    if not os.path.exists(b) or os.path.getsize(b) != os.path.getsize(s):
        t = f"{b}.{abs(hash(p))}.tmp"
        shutil.copyfile(s, t); os.chmod(t, 0o644); os.replace(t, b)
    g = p.split("/")
    return {"path": p, "group": "windows" if len(g) == 1 else g[2] if g[2] != "Installers" else (g[3] if len(g) > 4 else "Helium"),
            "size": os.path.getsize(s), "sha256": h}
with ThreadPoolExecutor(4) as ex: files = list(ex.map(one, paths))
json.dump({"schema": 1, "variant": "netinstall", "version": ver, "commit": commit, "files": files},
          open(os.path.join(out, "manifest.json"), "w"), indent=1)
tot = {}
for f in files: tot[f["group"]] = tot.get(f["group"], 0) + f["size"]
for k, v in tot.items(): print(f"  {k}: {v/1e6:.0f} MB")
PY
openssl pkeyutl -sign -rawin -inkey "$KEY" -in "$MIRROR/manifest.json" | od -An -v -tx1 | tr -d ' \n' > "$MIRROR/manifest.sig"
chmod 644 "$MIRROR"/manifest.*

step "ISO + immagine USB (in parallelo)"
xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V CWNETINST \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
  -o "$OUT_ISO.new" "$STAGE" >"$WORK/xorriso.log" 2>&1 & XP=$!
MB=$(( $(du -sm --apparent-size "$STAGE" | cut -f1) + 160 ))
rm -f "$OUT_USB.new"; truncate -s "${MB}M" "$OUT_USB.new"
sgdisk -n 1:2048:0 -t 1:0700 -c 1:CWNETINST "$OUT_USB.new" >/dev/null
SECT=$(sgdisk -i 1 "$OUT_USB.new" | awk '/Partition size/{print $3}')
LOOP=$(losetup -f --show -o $((2048*512)) --sizelimit $((SECT*512)) "$OUT_USB.new")
mkfs.vfat -F 32 -n CWNETINST "$LOOP" >/dev/null
mount "$LOOP" "$WORK/usb"
cp -r "$STAGE/." "$WORK/usb/"
umount "$WORK/usb"; losetup -d "$LOOP"; LOOP=""
wait $XP || { tail -20 "$WORK/xorriso.log"; exit 1; }
mv -f "$OUT_ISO.new" "$OUT_ISO"; mv -f "$OUT_USB.new" "$OUT_USB"

step "Verifica"
OUT_ISO="$OUT_ISO" OUT_USB="$OUT_USB" MIRROR="$MIRROR" bash "$REPO/iso/verify-netinstall.sh"
step "NETINSTALL_BUILD_DONE"
