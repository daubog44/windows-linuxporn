#!/bin/bash
# CachyWin Golden Image - avvia la VM golden in Audit Mode in modo DETERMINISTICO (su Proxmox).
#
# Perche' serve: l'autounattend della ISO sopprime l'OOBE e crea DevUser in AutoLogon, quindi il
# semplice "sendkey ctrl-shift-f3" all'OOBE e' una corsa (non c'e' schermata OOBE interattiva).
# Metodo primario (reseal, DETERMINISTICO): si costruisce una ISO audit one-off iniettando nel pass
# 'specialize' dell'autounattend un ultimo comando 'sysprep /audit /reboot', che riavvia in Audit
# Mode (Administrator built-in) PRIMA che oobeSystem crei DevUser. In Audit Mode NON gira la
# convergenza FirstLogon: si converge a mano come da golden/README.md (AutoSetup -> PostBootFinalize
# fino a --verify FAIL=0), poi golden/capture-golden.ps1.
# Metodo fallback (sendkey): boot della ISO sorgente e invio ripetuto di Ctrl+Shift+F3.
#
# NOTA IMPORTANTE (base CachyWin/ReviOS): l'autounattend NON e' un file sciolto sulla ISO (ne' root
# ISO9660 ne' root di boot.wim): e' bakato nell'immagine. Quindi il metodo 'reseal' qui (che patcha
# un autounattend.xml sciolto) funziona solo su ISO che ne hanno uno. Per la base CachyWin usa il
# fallback 'sendkey' oppure — soprattutto — NON serve Audit Mode: il golden validato (scripts/release.sh
# --golden) converge come DevUser e poi esegue golden/capture-golden.ps1 come DevUser elevato
# (pulizia Appx/WSL in contesto utente + sysprep), senza passare dall'Audit Mode.
#
# Uso: golden/start-audit.sh [reseal|sendkey] [VMID] [src-iso]
#   default: reseal 9002 /var/lib/vz/template/iso/_v36.iso
set -u
MODE="${1:-reseal}"; VMID="${2:-9002}"
SRC_ISO="${3:-${SRC_ISO:-/var/lib/vz/template/iso/_v36.iso}}"
ISO_DIR=/var/lib/vz/template/iso
AUDIT_ISO="$ISO_DIR/_v39_golden_audit.iso"
MAC="BC:24:11:F3:17:A9"

# --- guardie -----------------------------------------------------------------
case "$VMID" in 9001) echo "VM 9001 (gav-L2a) protetta: mai come golden/audit"; exit 1;; esac
[ "$VMID" = "9002" ] || echo "ATTENZIONE: VMID=$VMID (atteso 9002)"
command -v qm >/dev/null || { echo "qm non trovato: eseguire su Proxmox"; exit 1; }
test -f "$SRC_ISO" || { echo "ISO sorgente non trovata: $SRC_ISO"; exit 1; }

recreate_vm() {  # $1 = iso da bootare, $2 = extra args per audit (link_down per offline)
  local iso="$1"
  qm stop "$VMID" --skiplock 1 2>/dev/null || true; sleep 2
  qm destroy "$VMID" --purge 1 2>/dev/null || true
  qm create "$VMID" --name "v39-golden-audit" --memory 4096 --cores 4 --ostype win11 --machine q35 --bios ovmf \
    --scsihw virtio-scsi-pci --agent enabled=1 --serial0 socket --vga std --cpu host \
    --efidisk0 local-zfs:1,efitype=4m,pre-enrolled-keys=1 \
    --tpmstate0 local-zfs:4,version=v2.0 \
    --sata0 local-zfs:40 --sata1 local-zfs:10 \
    --net0 virtio=$MAC,bridge=vmbr0,link_down=1 \
    --boot order=sata0 \
    --args "-drive file=$iso,if=none,id=us,format=raw,readonly=on -device usb-storage,drive=us,bootindex=0"
  qm start "$VMID"
}

build_audit_iso() {
  # Inietta in specialize un ultimo RunSynchronousCommand 'sysprep /audit /reboot' nell'autounattend
  # gia' presente sulla ISO (preserva le sostituzioni disco/partizione), poi re-graft via xorriso.
  local STAGE=/root/audit_stage WORK=/root/audit_work M=/mnt/audit_src
  rm -rf "$STAGE" "$WORK"; mkdir -p "$STAGE" "$WORK" "$M"
  mount -o ro,loop "$SRC_ISO" "$M" || { echo "mount ISO fallito"; return 1; }
  (cd "$M" && tar --exclude='sources/install*.swm' -cf - .) | (cd "$STAGE" && tar -xf -)
  local GRAFTS=(); for s in "$M"/sources/install*.swm; do GRAFTS+=("sources/$(basename "$s")=$s"); done
  chmod -R u+w "$STAGE"
  if [ ! -f "$STAGE/autounattend.xml" ]; then
    umount "$M" 2>/dev/null || true
    echo "autounattend.xml NON presente come file sciolto sulla ISO (e' bakato nell'immagine base)."
    echo "Il metodo 'reseal' non e' applicabile a questa ISO. Opzioni:"
    echo "  - usa 'golden/start-audit.sh sendkey $VMID $SRC_ISO' (best-effort), oppure"
    echo "  - usa 'scripts/release.sh <ver> --golden' che NON richiede Audit Mode (converge come"
    echo "    DevUser e cattura via capture-golden.ps1 come DevUser elevato)."
    return 2
  fi
  python3 - "$STAGE/autounattend.xml" <<'PY' || { echo "injection fallita"; umount "$M"; return 1; }
import sys, xml.etree.ElementTree as ET
p = sys.argv[1]
ns = 'urn:schemas-microsoft-com:unattend'
wcm = 'http://schemas.microsoft.com/WMIConfig/2002/State'
ET.register_namespace('', ns); ET.register_namespace('wcm', wcm)
t = ET.parse(p); r = t.getroot()
def q(tag): return f'{{{ns}}}{tag}'
spec = None
for s in r.findall(q('settings')):
    if s.get('pass') == 'specialize': spec = s; break
assert spec is not None, 'pass specialize mancante'
comp = None
for c in spec.findall(q('component')):
    if c.get('name') == 'Microsoft-Windows-Deployment': comp = c; break
assert comp is not None, 'componente Deployment specialize mancante'
rs = comp.find(q('RunSynchronous'))
if rs is None: rs = ET.SubElement(comp, q('RunSynchronous'))
orders = [int(o.text) for o in rs.findall(f'{q("RunSynchronousCommand")}/{q("Order")}') if o.text]
nxt = (max(orders)+1) if orders else 1
# evita doppie iniezioni
for cmd in rs.findall(q('RunSynchronousCommand')):
    pe = cmd.find(q('Path'))
    if pe is not None and pe.text and 'sysprep.exe' in pe.text.lower() and '/audit' in pe.text.lower():
        print('audit gia presente, nessuna modifica'); sys.exit(0)
rc = ET.SubElement(rs, q('RunSynchronousCommand')); rc.set(f'{{{wcm}}}action', 'add')
ET.SubElement(rc, q('Order')).text = str(nxt)
ET.SubElement(rc, q('Path')).text = r'%WINDIR%\System32\Sysprep\sysprep.exe /audit /reboot /quiet'
t.write(p, encoding='utf-8', xml_declaration=True)
print(f'iniettato sysprep /audit /reboot come Order {nxt}')
PY
  umount "$M"
  echo "=== build ISO audit ($AUDIT_ISO) ==="
  # part2 (FAT32) per boot UEFI: riusa quella della USB sorgente
  local SRC_USB="${SRC_ISO%.iso}_usb8g.img"
  local P1S P1E P1N
  P1S=$(sgdisk -p "$SRC_USB" | awk '$1=="1"{print $2}')
  P1E=$(sgdisk -p "$SRC_USB" | awk '$1=="1"{print $3}')
  P1N=$((P1E - P1S + 1))
  dd if="$SRC_USB" of="$WORK/part2.img" bs=1M iflag=skip_bytes,count_bytes skip=$((P1S*512)) count=$((P1N*512)) status=none
  # NB: la part2 della USB contiene lo stesso autounattend non-audit; il boot UEFI usa pero' quello
  # su ISO9660 (STAGE) che e' stato patchato. Per coerenza, iniettiamo anche nella part2 FAT32:
  local U; U=$(mktemp -d /mnt/audit_usb.XXXXXX)
  local L; L=$(losetup -f --show -o $((P1S*512)) --sizelimit $((P1N*512)) "$WORK/part2.img")
  if mount "$L" "$U" 2>/dev/null; then
    if [ -f "$U/autounattend.xml" ]; then cp -f "$STAGE/autounattend.xml" "$U/autounattend.xml"; fi
    sync; umount "$U"
  fi
  losetup -d "$L" 2>/dev/null || true; rmdir "$U" 2>/dev/null || true
  xorriso -as mkisofs -iso-level 3 -full-iso9660-filenames -J -joliet-long -r -V WIN11U \
    -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
    -eltorito-alt-boot -e efi/microsoft/boot/efisys_noprompt.bin -no-emul-boot \
    -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
    -append_partition 2 a2a0d0ebe5b9334487c068b6b72699c7 "$WORK/part2.img" \
    -appended_part_as_gpt -o "$AUDIT_ISO" -graft-points "$STAGE" "${GRAFTS[@]}" && echo XOK
  rm -rf "$STAGE" "$WORK"
  ls -lh "$AUDIT_ISO"
}

wait_audit() {  # attende QGA + login Administrator (Audit Mode), non DevUser
  echo "=== attesa Audit Mode (QGA + whoami=administrator) ==="
  local START; START=$(date +%s)
  for i in $(seq 1 120); do
    sleep 30
    local EL=$(( $(date +%s) - START ))
    if qm guest cmd "$VMID" ping >/dev/null 2>&1; then
      local who
      who=$(qm guest exec "$VMID" --timeout 0 -- cmd /c "echo %USERNAME%" 2>/dev/null | python3 -c 'import sys,json;print(json.load(sys.stdin).get("out-data","").strip())' 2>/dev/null)
      echo "[$i|${EL}s] QGA=yes USER=$who"
      case "${who,,}" in
        *administrator*) echo "=== AUDIT MODE attivo a ${EL}s (Administrator) ==="; return 0;;
        *devuser*)       echo "ERRORE: e' avviato DevUser (OOBE), non Audit Mode"; return 2;;
      esac
    else
      echo "[$i|${EL}s] QGA=no"
    fi
  done
  echo "TIMEOUT attesa Audit Mode"; return 1
}

case "$MODE" in
  reseal)
    build_audit_iso || { echo "build_audit_iso FALLITA"; exit 1; }
    recreate_vm "$AUDIT_ISO"
    wait_audit; rc=$?
    [ $rc -eq 0 ] && echo "GOLDEN_AUDIT_READY VMID=$VMID (ora: convergere e poi capture-golden.ps1)"
    exit $rc
    ;;
  sendkey)
    recreate_vm "$SRC_ISO"
    echo "=== invio ripetuto Ctrl+Shift+F3 nella finestra OOBE (fallback non deterministico) ==="
    for i in $(seq 1 90); do sleep 20; qm sendkey "$VMID" ctrl-shift-f3 2>/dev/null || true; done
    wait_audit; exit $?
    ;;
  *) echo "modo non valido: $MODE (usa reseal|sendkey)"; exit 1;;
esac
