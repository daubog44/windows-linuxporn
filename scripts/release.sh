#!/bin/bash
# CachyWin release pipeline (eseguito su Proxmox, dentro /root/cachywin-repo)
# Uso: scripts/release.sh v36 [--golden]
#   (default)  1) verifica repo pulito  2) build ISO+IMG  3) verify due layer
#              4) aggiorna releases/manifest.json  5) commit + tag + push bare mirror
#   --golden   dopo build+verify esegue l'intera golden pipeline su VM 9002 e aggiunge al
#              manifest una entry 'variant: golden' (sha256 WIM, commit, tempi reali). La release
#              normale non viene toccata; nessuna ISO/WIM esistente viene cancellata.
set -euo pipefail
GOLDEN=0; VER=""
for a in "$@"; do case "$a" in --golden) GOLDEN=1;; *) VER="$a";; esac; done
[ -n "$VER" ] || { echo "versione mancante (es. scripts/release.sh v36 [--golden])"; exit 1; }
REPO="$(cd "$(dirname "$0")/.." && pwd)"
ISO_DIR=/var/lib/vz/template/iso
cd "$REPO"
if [ -n "$(git status --porcelain)" ]; then echo "ERRORE: working tree non pulito. Commit prima del rilascio."; git status --short; exit 1; fi
COMMIT=$(git rev-parse --short HEAD)

# --- build + verify ISO normale ----------------------------------------------
bash "$REPO/iso/build-${VER}.sh"   | tee "/root/build_${VER}.log"
bash "$REPO/iso/verify-${VER}.sh"  | tee "/root/verify_${VER}.log"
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

# --- golden pipeline (opzionale) ---------------------------------------------
if [ "$GOLDEN" -eq 1 ]; then
  echo "=================== GOLDEN PIPELINE (VM 9002) ==================="
  VMID=9002
  GWIM=/root/golden/install.wim
  GOLDEN_ISO="$ISO_DIR/_${VER}_golden.iso"
  TSTART=$(date +%s)

  qgaexec() { qm guest exec "$VMID" --timeout 0 -- powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$1" 2>/dev/null \
    | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d.get("out-data","").strip())' 2>/dev/null; }

  # 1) E2E sulla ISO normale (release gate): deve passare prima di catturare il golden
  echo "--- [golden 1/7] E2E ISO normale (gate) ---"
  E2E_ISO="$ISO" E2E_LOG=/root/e2e_${VER}.log bash "$REPO/scripts/e2e-test.sh" || { echo "E2E normale FALLITA: golden annullato"; exit 1; }

  # 2) Audit Mode deterministico su 9002
  echo "--- [golden 2/7] Audit Mode (reseal) ---"
  SRC_ISO="$ISO" bash "$REPO/golden/start-audit.sh" reseal "$VMID" "$ISO" || { echo "Audit Mode non raggiunto"; exit 1; }

  # 3) Convergenza in Audit Mode come FirstLogon (AutoSetup + PostBootFinalize) fino a FAIL=0
  echo "--- [golden 3/7] Convergenza in Audit Mode ---"
  APPLY0=$(date +%s)
  qgaexec "& 'C:\\Windows\\Setup\\Scripts\\V30-AutoSetup.ps1'" || true
  qgaexec "shutdown.exe /r /t 3 /f" || true
  sleep 60
  CONV_OK=0; CONV_SEC=0
  for i in $(seq 1 160); do
    sleep 30
    qm guest cmd "$VMID" ping >/dev/null 2>&1 || { echo "[$i] QGA=no"; continue; }
    S=$(qgaexec "& 'C:\\Program Files\\CachyWin\\cachywin-control.exe' --verify --ignore-user | Select-Object -First 1; Write-Output \"EXIT=\$LASTEXITCODE\"")
    echo "[$i] $S"
    if echo "$S" | grep -q 'EXIT=0'; then CONV_OK=1; CONV_SEC=$(( $(date +%s) - APPLY0 )); echo "=== CONVERGED (audit) in ${CONV_SEC}s ==="; break; fi
  done
  [ "$CONV_OK" -eq 1 ] || { echo "Convergenza audit non raggiunta: golden annullato"; exit 1; }

  # 4) capture-golden.ps1 (gate bloccante + sysprep /generalize /shutdown)
  echo "--- [golden 4/7] capture-golden.ps1 (sysprep) ---"
  # capture-golden.ps1 non e' nel $OEM$: lo copiamo nella VM e lo eseguiamo
  B64=$(base64 -w0 "$REPO/golden/capture-golden.ps1")
  qgaexec "[IO.File]::WriteAllBytes('C:\\Windows\\Temp\\capture-golden.ps1',[Convert]::FromBase64String('$B64'))"
  qgaexec "& 'C:\\Windows\\Temp\\capture-golden.ps1' -Commit '$COMMIT'" || true
  echo "Attendo lo spegnimento della VM (sysprep /shutdown)..."
  for i in $(seq 1 60); do sleep 15; [ "$(qm status "$VMID" | awk '{print $2}')" = "stopped" ] && break; done
  [ "$(qm status "$VMID" | awk '{print $2}')" = "stopped" ] || { echo "VM non spenta dopo sysprep"; exit 1; }

  # 5) cattura WIM dal block device (NTFS-3G)
  echo "--- [golden 5/7] capture-wim.sh ---"
  bash "$REPO/golden/capture-wim.sh" "$VMID" "$GWIM" "Windows 11 IoT Enterprise LTSC 2024" LZX
  WIM_SHA=$(sha256sum "$GWIM" | awk '{print $1}'); WIM_SIZE=$(stat -c%s "$GWIM")

  # 6) build ISO golden + verifica due layer
  echo "--- [golden 6/7] build-golden-iso.sh ---"
  SRC_ISO="$ISO" bash "$REPO/golden/build-golden-iso.sh" "$GWIM" "$GOLDEN_ISO" "$ISO"
  GISO_SHA=$(sha256sum "$GOLDEN_ISO" | awk '{print $1}'); GISO_SIZE=$(stat -c%s "$GOLDEN_ISO")

  # 7) E2E completo sulla ISO golden (misura apply/convergenza reali)
  echo "--- [golden 7/7] E2E ISO golden ---"
  GCONV0=$(date +%s)
  E2E_ISO="$GOLDEN_ISO" E2E_EXPECT_SHA="$GISO_SHA" E2E_EXPECT_SIZE="$GISO_SIZE" E2E_LABEL=golden \
    E2E_LOG=/root/e2e_${VER}_golden.log bash "$REPO/scripts/e2e-test.sh" || { echo "E2E golden FALLITA"; exit 1; }
  GCONV_SEC=$(( $(date +%s) - GCONV0 ))
  TTOTAL=$(( $(date +%s) - TSTART ))

  python3 - "$REPO/releases/manifest.json" "$VER" "$GISO_SIZE" "$GISO_SHA" "$WIM_SIZE" "$WIM_SHA" "$COMMIT" "$CONV_SEC" "$GCONV_SEC" "$TTOTAL" <<'PY'
import json,sys,datetime
path,ver,gsz,gsha,wsz,wsha,commit,conv,gconv,ttot=sys.argv[1:11]
with open(path) as f: m=json.load(f)
m.setdefault('releases',[]).append({
  'version':ver,'variant':'golden','releasedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),
  'commit':commit,
  'iso':{'file':f'/var/lib/vz/template/iso/_{ver}_golden.iso','size':int(gsz),'sha256':gsha},
  'wim':{'file':'/root/golden/install.wim','size':int(wsz),'sha256':wsha},
  'metrics':{'auditConvergenceSec':int(conv),'goldenE2eConvergenceSec':int(gconv),'goldenPipelineTotalSec':int(ttot)}})
with open(path,'w') as f: json.dump(m,f,indent=2); f.write('\n')
PY
  echo "GOLDEN_DONE iso=$GISO_SHA wim=$WIM_SHA auditConv=${CONV_SEC}s goldenConv=${GCONV_SEC}s total=${TTOTAL}s"
fi

# --- commit + tag + push ------------------------------------------------------
git add -A && git commit -m "release: ${VER}$([ "$GOLDEN" -eq 1 ] && echo ' + golden variant') (ISO ${ISO_SHA:0:12})" || true
git tag -f "$VER"
git push origin main --tags
echo "RELEASE_DONE ${VER} iso=${ISO_SHA} usb=${USB_SHA}$([ "$GOLDEN" -eq 1 ] && echo " golden=${GISO_SHA:-n/a}")"
