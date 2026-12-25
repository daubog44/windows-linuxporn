#!/bin/bash
# Avvia/ferma il mirror netinstall sul Proxmox. Unita' transitoria (non sopravvive al riavvio dell'host).
# Uso: scripts/netinstall-mirror.sh start|stop|status
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="${NET_MIRROR_ROOT:-/var/lib/vz/netinstall}"; BIND="${NET_BIND:-192.168.0.200}"; PORT="${NET_PORT:-8099}"
U=cachywin-netinstall-mirror
case "${1:-status}" in
  start) systemctl stop $U 2>/dev/null || true
         install -m 0644 "$REPO/scripts/netinstall-mirror.py" "$ROOT/mirror.py"
         systemd-run --quiet --unit=$U -p DynamicUser=yes -p ProtectSystem=strict -p ProtectHome=yes \
           -p NoNewPrivileges=yes python3 -I "$ROOT/mirror.py" "$ROOT" "$BIND" "$PORT"
         sleep 1; systemctl is-active $U; echo "http://$BIND:$PORT/";;
  stop)  systemctl stop $U;;
  *)     systemctl is-active $U || true;;
esac
