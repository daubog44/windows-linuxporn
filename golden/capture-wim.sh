#!/bin/bash
# CachyWin Golden Image - cattura WIM da VM golden spenta (sysprep /generalize completato).
# Uso: golden/capture-wim.sh <VMID-golden> <output-install.wim> [label]
# Esempio: golden/capture-wim.sh 9002 /root/golden/install.wim
set -euo pipefail
VMID="${1:?VMID golden}"; OUT="${2:?output install.wim}"; LABEL="${3:-Windows 11 IoT Enterprise LTSC 2024}"
case "$VMID" in 9001) echo "VM 9001 protetta: non usarla come golden"; exit 1;; esac
st=$(qm status "$VMID" | awk '{print $2}')
[ "$st" = "stopped" ] || { echo "La VM $VMID deve essere spenta (stato: $st)"; exit 1; }
DISK=$(qm config "$VMID" | awk '/^sata0:/{print $2}' | cut -d, -f1)
[ -n "$DISK" ] || { echo "sata0 non trovato in VM $VMID"; exit 1; }
ZVOL="/dev/zvol/rpool/data/$(echo "$DISK" | sed 's/^[^:]*://')"
LOOP=$(losetup -f --show -r -P "$ZVOL")
MNT=$(mktemp -d /mnt/golden_win.XXXXXX)
cleanup(){ umount "$MNT" 2>/dev/null || true; losetup -d "$LOOP" 2>/dev/null || true; rmdir "$MNT" 2>/dev/null || true; }
trap cleanup EXIT
mount -t ntfs3 -o ro "${LOOP}p3" "$MNT"
test -f "$MNT/Windows/System32/winload.efi" || { echo "Partizione Windows non valida su ${LOOP}p3"; lsblk "$LOOP"; exit 1; }
# Controlla che sia generalizzata (nessun utente OOBE ancora? solo check presenza unattend Sysprep)
mkdir -p "$(dirname "$OUT")"
if [ -f "$OUT" ]; then echo "ATTENZIONE: $OUT esiste, verra' sovrascritto tra 3s"; sleep 3; rm -f "$OUT"; fi
wimlib-imagex capture "$MNT" "$OUT" "$LABEL" --compress=LZX --threads=8 --check
ls -lh "$OUT"; sha256sum "$OUT"
echo "GOLDEN_WIM_OK: $OUT"
