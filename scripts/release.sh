#!/bin/bash
# CachyWin release pipeline (eseguito su Proxmox, dentro /root/cachywin-repo)
# Uso: scripts/release.sh v36
#  1) verifica repo pulito  2) build ISO+IMG  3) verify due layer  4) aggiorna releases/manifest.json
#  5) commit + tag + push bare mirror /root/cachywin.git
set -euo pipefail
VER="${1:?versione (es. v36)}"
NUM="${VER#v}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
ISO_DIR=/var/lib/vz/template/iso
cd "$REPO"
if [ -n "$(git status --porcelain)" ]; then echo "ERRORE: working tree non pulito. Commit prima del rilascio."; git status --short; exit 1; fi
bash "$REPO/iso/build-${VER}.sh" | tee "/root/build_${VER}.log"
bash "$REPO/iso/verify-${VER}.sh" | tee "/root/verify_${VER}.log"
ISO="$ISO_DIR/_${VER}.iso"; USB="$ISO_DIR/_${VER}_usb8g.img"
ISO_SIZE=$(stat -c%s "$ISO"); USB_SIZE=$(stat -c%s "$USB")
ISO_SHA=$(sha256sum "$ISO" | awk '{print $1}'); USB_SHA=$(sha256sum "$USB" | awk '{print $1}')
python3 - "$REPO/releases/manifest.json" "$VER" "$ISO_SIZE" "$ISO_SHA" "$USB_SIZE" "$USB_SHA" <<'PY'
import json,sys,datetime
path,ver,isz,isha,usz,usha=sys.argv[1:7]
with open(path) as f: m=json.load(f)
m.setdefault('releases',[]).append({'version':ver,'releasedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'iso':{'file':f'/var/lib/vz/template/iso/_{ver}.iso','size':int(isz),'sha256':isha},'usbImg':{'file':f'/var/lib/vz/template/iso/_{ver}_usb8g.img','size':int(usz),'sha256':usha}})
m['latest']=ver
with open(path,'w') as f: json.dump(m,f,indent=2); f.write('\n')
PY
git add -A && git commit -m "release: ${VER} (ISO ${ISO_SHA:0:12})" || true
git tag -f "$VER"
git push origin main --tags
echo "RELEASE_DONE ${VER} iso=${ISO_SHA} usb=${USB_SHA}"
