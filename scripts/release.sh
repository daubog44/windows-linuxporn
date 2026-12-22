#!/bin/bash
# CachyWin release pipeline (eseguito su Proxmox, dentro /root/cachywin-repo)
# Uso: scripts/release.sh v36 [--golden | --golden-only]
#   (default)     1) verifica repo pulito  2) build ISO+IMG  3) verify due layer
#                 4) aggiorna releases/manifest.json  5) commit + tag + push bare mirror
#   --golden      dopo build+verify esegue l'intera golden pipeline su VM 9002 e aggiunge al
#                 manifest una entry 'variant: golden' (sha256 WIM, commit, tempi reali). La release
#                 normale non viene toccata; nessuna ISO/WIM esistente viene cancellata.
#   --golden-only salta la build/release normale (l'ISO _${VER}.iso deve gia' esistere ed essere
#                 nel manifest) ed esegue SOLO la golden pipeline + entry 'variant: golden'. Utile
#                 per rifare/correggere la sola golden di una versione gia' rilasciata (es. v39).
set -euo pipefail
GOLDEN=0; GOLDEN_ONLY=0; VER=""
for a in "$@"; do case "$a" in --golden) GOLDEN=1;; --golden-only) GOLDEN=1; GOLDEN_ONLY=1;; *) VER="$a";; esac; done
[ -n "$VER" ] || { echo "versione mancante (es. scripts/release.sh v36 [--golden|--golden-only])"; exit 1; }
REPO="$(cd "$(dirname "$0")/.." && pwd)"
ISO_DIR=/var/lib/vz/template/iso
cd "$REPO"
if [ -n "$(git status --porcelain)" ]; then echo "ERRORE: working tree non pulito. Commit prima del rilascio."; git status --short; exit 1; fi
COMMIT=$(git rev-parse --short HEAD)

ISO="$ISO_DIR/_${VER}.iso"; USB="$ISO_DIR/_${VER}_usb8g.img"
if [ "$GOLDEN_ONLY" -eq 1 ]; then
  echo "=== --golden-only: salto build/release normale, uso l'ISO esistente $ISO ==="
  test -f "$ISO" || { echo "ERRORE: $ISO non esiste (serve una release normale $VER gia' fatta)"; exit 1; }
else
  # --- build + verify ISO normale --------------------------------------------
  bash "$REPO/iso/build-${VER}.sh"   | tee "/root/build_${VER}.log"
  bash "$REPO/iso/verify-${VER}.sh"  | tee "/root/verify_${VER}.log"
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
fi

# --- golden pipeline (opzionale) ---------------------------------------------
# Il golden e' una VARIANTE OPZIONALE "VM-optimized" (roadmap punto 2, Opzione B): capture-golden.ps1
# usa `sysprep /generalize /oobe /mode:vm /shutdown` (SID resettato, ri-rilevazione hardware SALTATA ->
# niente reseal kernel LA57 che fallisce offline). Garantita solo su VM con lo stesso profilo HW
# virtuale; la ISO/USB normale (full generalize) resta il default universale/real-PC. Override con
# env CACHYWIN_SYSPREP_ARGS (letto da capture-golden.ps1).
if [ "$GOLDEN" -eq 1 ]; then
  echo "=================== GOLDEN PIPELINE (VM 9002, VM-optimized /mode:vm) ==================="
  SYSPREP_MODE="${CACHYWIN_SYSPREP_ARGS:-/generalize /oobe /mode:vm /shutdown /quiet}"
  VMID=9002
  GWIM=/root/golden/install.wim
  GOLDEN_ISO="$ISO_DIR/_${VER}_golden.iso"
  TSTART=$(date +%s)

  qgaexec() { qm guest exec "$VMID" --timeout 0 -- powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$1" 2>/dev/null \
    | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d.get("out-data","").strip())' 2>/dev/null; }

  # 1) E2E sulla ISO normale (release gate): deve passare prima di catturare il golden
  echo "--- [golden 1/7] E2E ISO normale (gate) ---"
  E2E_ISO="$ISO" E2E_LOG=/root/e2e_${VER}.log bash "$REPO/scripts/e2e-test.sh" || { echo "E2E normale FALLITA: golden annullato"; exit 1; }

  # 1b) SETTLE: assesta il component store con reboot-until-clean PRIMA del sysprep.
  #     Il debloat ReviOS rimuove FoD (WorkFolders, EnterpriseClientSync, ...) completandoli hr=0x0
  #     ma lasciando una sessione CBS pendente ("reboot count: 1"). Se si cattura cosi', il WIM
  #     generalizzato porta RebootPending/SessionsPending: al deploy l'OOBE non puo' finalizzare il
  #     servicing offline -> IMAGE_STATE_UNDEPLOYABLE -> "Why did my PC restart?" -> niente logon
  #     DevUser -> LicenseStatus resta 5 -> golden-state.json assente. Un reboot finalizza la
  #     sessione CBS; ripetiamo finche' il pending non sparisce (max 3 cicli).
  echo "--- [golden 1b/7] SETTLE component store (reboot-until-clean prima del sysprep) ---"
  # La chiave SessionsPending esiste sempre (storico sessioni CBS completate) e un reboot non la
  # svuota: si blocca solo sul VALORE 'Pending' o su sessioni incomplete (Complete<>1), non sulla
  # mera esistenza della chiave (altrimenti il settle farebbe 3 reboot inutili e abortirebbe).
  PEND_PS='$cbs="HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing"; $w=@(); if(Test-Path "$cbs\RebootPending"){$w+="RebootPending"}; if(Test-Path "$cbs\RebootInProgress"){$w+="RebootInProgress"}; if(Test-Path "$cbs\PackagesPending"){$w+="PackagesPending"}; $sp=Get-Item "$cbs\SessionsPending" -EA 0; if($sp){ if($sp.GetValueNames() -contains "Pending"){$w+="SessionsPendingValue"}; $inc=@($sp.GetSubKeyNames()|?{[int]((Get-Item "$cbs\SessionsPending\$_" -EA 0).GetValue("Complete")) -ne 1}).Count; if($inc -gt 0){$w+="SessionsIncomplete=$inc"} }; if(Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"){$w+="WURebootRequired"}; if(@((Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" -Name PendingFileRenameOperations -EA 0).PendingFileRenameOperations|?{$_ -and $_.Trim()}).Count -gt 0){$w+="PendingFileRename"}; if($w.Count){"PENDING="+($w -join ",")}else{"CLEAN"}'
  for cycle in 1 2 3; do
    P=$(qgaexec "$PEND_PS"); P=${P:-UNREACHABLE}
    echo "  [settle $cycle] stato component store: $P"
    [ "$P" = "CLEAN" ] && break
    echo "  [settle $cycle] reboot per assestare il servicing..."
    qgaexec 'shutdown.exe /r /t 3 /f' >/dev/null
    sleep 60
    for i in $(seq 1 40); do qm guest cmd "$VMID" ping >/dev/null 2>&1 && break; sleep 10; done
    sleep 45
  done
  P=$(qgaexec "$PEND_PS"); P=${P:-UNREACHABLE}
  if [ "$P" != "CLEAN" ]; then
    echo "ATTENZIONE: component store ancora '$P' dopo 3 reboot: capture-golden abortira' (gate pending). Golden annullato."
    exit 1
  fi
  echo "  SETTLE OK: component store pulito, pronto per sysprep/generalize."

  # 2) La VM e' gia' convergente come DevUser dall'E2E gate. La pulizia per-utente (Appx non
  #    provisioned come Zed, distro WSL) e sysprep vanno eseguiti in contesto UTENTE ELEVATO:
  #    WSL e gli Appx per-utente NON sono gestibili come SYSTEM, e sysprep richiede elevazione.
  #    Un task pianificato come DevUser /RL HIGHEST soddisfa entrambe le condizioni. Senza questa
  #    pulizia sysprep /generalize fallisce con 0x80073cf2 (es. pacchetto ZedIndustries.Zed).
  echo "--- [golden 2/6] capture-golden.ps1 come DevUser elevato (cleanup Appx/WSL + sysprep) ---"
  B64=$(base64 -w0 "$REPO/golden/capture-golden.ps1")
  qgaexec "[IO.File]::WriteAllBytes('C:\\Windows\\Temp\\capture-golden.ps1',[Convert]::FromBase64String('$B64'))" >/dev/null
  CGCMD="powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\\Windows\\Temp\\capture-golden.ps1 -Commit $COMMIT"
  qgaexec "schtasks.exe /Create /TN CachyGoldenCapture /TR '$CGCMD' /SC ONCE /ST 23:59 /RU DevUser /RP 'DevWin11!2026' /RL HIGHEST /F | Out-Null; schtasks.exe /Run /TN CachyGoldenCapture | Out-Null; 'capture task avviato'"
  echo "Attendo lo spegnimento della VM (sysprep /generalize /shutdown)..."
  for i in $(seq 1 80); do sleep 15; [ "$(qm status "$VMID" | awk '{print $2}')" = "stopped" ] && break; done
  [ "$(qm status "$VMID" | awk '{print $2}')" = "stopped" ] || { echo "VM non spenta dopo sysprep: vedi C:\\Windows\\System32\\Sysprep\\Panther\\setuperr.log"; exit 1; }
  # 3) cattura WIM dal block device (NTFS-3G) + metadati edizione (altrimenti Setup: license terms)
  echo "--- [golden 3/6] capture-wim.sh ---"
  bash "$REPO/golden/capture-wim.sh" "$VMID" "$GWIM" "Windows 11 IoT Enterprise LTSC 2024" LZX
  WIM_SHA=$(sha256sum "$GWIM" | awk '{print $1}'); WIM_SIZE=$(stat -c%s "$GWIM")

  # 4) build ISO golden + verifica due layer
  echo "--- [golden 4/6] build-golden-iso.sh ---"
  SRC_ISO="$ISO" bash "$REPO/golden/build-golden-iso.sh" "$GWIM" "$GOLDEN_ISO" "$ISO"
  GISO_SHA=$(sha256sum "$GOLDEN_ISO" | awk '{print $1}'); GISO_SIZE=$(stat -c%s "$GOLDEN_ISO")

  # 5) E2E completo sulla ISO golden (misura apply/convergenza reali)
  echo "--- [golden 5/6] E2E ISO golden ---"
  GCONV0=$(date +%s)
  E2E_ISO="$GOLDEN_ISO" E2E_EXPECT_SHA="$GISO_SHA" E2E_EXPECT_SIZE="$GISO_SIZE" E2E_LABEL=golden \
    E2E_LOG=/root/e2e_${VER}_golden.log bash "$REPO/scripts/e2e-test.sh" || { echo "E2E golden FALLITA"; exit 1; }
  GCONV_SEC=$(( $(date +%s) - GCONV0 ))
  TTOTAL=$(( $(date +%s) - TSTART ))

  # 6) entry manifest variant golden
  GUSB="$ISO_DIR/_${VER}_golden_usb8g.img"
  GUSB_SHA=""; GUSB_SIZE=""
  if [ -f "$GUSB" ]; then GUSB_SHA=$(sha256sum "$GUSB" | awk '{print $1}'); GUSB_SIZE=$(stat -c%s "$GUSB"); fi
  python3 - "$REPO/releases/manifest.json" "$VER" "$GISO_SIZE" "$GISO_SHA" "$WIM_SIZE" "$WIM_SHA" "$COMMIT" "$GCONV_SEC" "$TTOTAL" "$SYSPREP_MODE" "$GUSB_SIZE" "$GUSB_SHA" <<'PY'
import json,sys,datetime
path,ver,gsz,gsha,wsz,wsha,commit,gconv,ttot,spmode,gusz,gusha=sys.argv[1:13]
with open(path) as f: m=json.load(f)
entry={
  'version':ver,'variant':'golden','variantNote':'VM-optimized (sysprep /mode:vm): supportata solo su VM con lo stesso profilo HW virtuale; NON universale/real-PC. La ISO normale resta il default universale.',
  'releasedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),
  'commit':commit,'sysprepMode':spmode,
  'iso':{'file':f'/var/lib/vz/template/iso/_{ver}_golden.iso','size':int(gsz),'sha256':gsha},
  'wim':{'file':'/root/golden/install.wim','size':int(wsz),'sha256':wsha},
  'metrics':{'goldenE2eConvergenceSec':int(gconv),'goldenPipelineTotalSec':int(ttot)}}
if gusz and gusha:
  entry['usbImg']={'file':f'/var/lib/vz/template/iso/_{ver}_golden_usb8g.img','size':int(gusz),'sha256':gusha}
m.setdefault('releases',[]).append(entry)
with open(path,'w') as f: json.dump(m,f,indent=2); f.write('\n')
PY
  echo "GOLDEN_DONE iso=$GISO_SHA wim=$WIM_SHA goldenConv=${GCONV_SEC}s total=${TTOTAL}s"
fi

# --- commit + tag + push ------------------------------------------------------
if [ "$GOLDEN_ONLY" -eq 1 ]; then
  git add -A && git commit -m "release: ${VER} golden variant (golden=${GISO_SHA:0:12})" || true
  git push origin main || true
  echo "RELEASE_DONE ${VER} golden-only golden=${GISO_SHA:-n/a}"
else
  git add -A && git commit -m "release: ${VER}$([ "$GOLDEN" -eq 1 ] && echo ' + golden variant') (ISO ${ISO_SHA:0:12})" || true
  git tag -f "$VER"
  git push origin main --tags
  echo "RELEASE_DONE ${VER} iso=${ISO_SHA} usb=${USB_SHA}$([ "$GOLDEN" -eq 1 ] && echo " golden=${GISO_SHA:-n/a}")"
fi
