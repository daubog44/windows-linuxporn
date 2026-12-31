#!/bin/bash
# RAM a riposo della VM 9002 senza WMI ne' PowerShell (docs/RAM.md). Gira su Proxmox, VM con QEMU Guest Agent e rete.
#
#   scripts/ram-probe.sh <etichetta> [minuti...]     (default: 2 5 8 10)
#
# Riavvia la VM, poi legge la sonda a ogni scadenza. JSON in $OUT (/root/cw-ram). Serve la sessione di DevUser aperta:
# senza autologon si misura la schermata di accesso, che usa decine di MB in meno. La riga stampa session=desktop|logon.
set -euo pipefail
VM=9002; REPO="$(cd "$(dirname "$0")/.." && pwd)"; OUT="${OUT:-/root/cw-ram}"; HOSTIP="${HOSTIP:-192.168.0.200}"
EXE="$REPO/control/cachywin-memprobe/cachywin-memprobe.exe"; GEXE='C:\ProgramData\CachyWin\memprobe.exe'
L="${1:?etichetta mancante}"; shift; [ $# -gt 0 ] || set -- 2 5 8 10
mkdir -p "$OUT"
gx() { qm guest exec "$VM" --timeout 60 -- "$@" | python3 -c 'import sys,json; d=json.load(sys.stdin); sys.stdout.write(d.get("out-data","")); sys.exit(d.get("exitcode",3))'; }
wait_qga() { for _ in $(seq 90); do qm guest cmd "$VM" ping >/dev/null 2>&1 && return 0; sleep 2; done; echo "QGA assente"; return 1; }
qm status "$VM" | grep -q running || qm start "$VM"
wait_qga
WWW=$(mktemp -d); cp "$EXE" "$WWW/memprobe.exe"
python3 -m http.server 8138 --bind "$HOSTIP" --directory "$WWW" >/dev/null 2>&1 & SRV=$!
trap 'kill $SRV 2>/dev/null || true; rm -rf "$WWW"' EXIT
sleep 1; kill -0 $SRV 2>/dev/null || { echo "ERRORE: porta 8138 occupata su $HOSTIP"; exit 1; }
gx curl.exe -sf -o "$GEXE" "http://$HOSTIP:8138/memprobe.exe" || { echo "ERRORE: la VM non scarica la sonda (rete?)"; exit 1; }
qm shutdown "$VM" --timeout 150; qm start "$VM"; T0=$(date +%s); wait_qga
for m in "$@"; do
  while [ $(( $(date +%s) - T0 )) -lt $((m * 60)) ]; do sleep 2; done
  F="$OUT/$L.$m.json"; gx "$GEXE" --pfn --json > "$F"
  python3 - "$F" "$L" "$m" <<'P'
import json, sys
d = json.load(open(sys.argv[1])); a = lambda k: d.get("pfnMB", {}).get(k, {}).get("Active", 0)
names = {p["name"].lower() for p in d["proc"]}
print(f"{sys.argv[2]} {sys.argv[3]}min session={'desktop' if 'smooth.exe' in names else 'logon'} used={d['usedMB']:.0f} commit={d['commitMB']:.0f} "
      f"nonpaged={d['nonPagedPoolMB']:.0f} paged={d['pagedPoolResidentMB']:.0f} modified={d['modifiedMB']:.0f} private={d['privateWsSumMB']:.0f} "
      f"compressed={d['compressionStoreMB']:.0f} file={a('MappedFile'):.0f} driverLocked={a('DriverLocked'):.0f} etw={d['etwBuffersMB']:.1f} proc={d['processes']:.0f} thr={d['threads']:.0f}")
P
done
