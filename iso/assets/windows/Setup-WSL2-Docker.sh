#!/bin/bash
# CachyWin v36: Docker Engine in WSL2 — offline bundle first (static binaries + hello-world image),
# online apt fallback only if the offline bundle is not present.
set -euo pipefail
echo "=== CachyWin v36: Docker Engine Nativo in WSL 2 (offline bundle, zero Docker Desktop) ==="
RUN() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }
if [ ! -f /etc/wsl.conf ]; then
  echo "Installando /etc/wsl.conf con systemd=true..."
  RUN tee /etc/wsl.conf >/dev/null <<'EOF'
[boot]
systemd=true
[automount]
enabled=true
options="metadata,umask=22,fmask=11"
[interop]
enabled=true
appendWindowsPath=true
EOF
fi

OFF_BIN=/mnt/c/ProgramData/CachyWin/WSL/docker.tgz
OFF_IMG=/mnt/c/ProgramData/CachyWin/WSL/hello-world.tar
DEST=/usr/local/libexec/cachywin-docker
if [ -f "$OFF_BIN" ]; then
  echo "Bundle offline trovato ($OFF_BIN): estrazione Docker Engine statico..."
  RUN mkdir -p "$DEST" /usr/local/bin
  RUN sh -c "rm -rf '$DEST'/* 2>/dev/null || true"
  RUN tar -C "$DEST" --strip-components=1 -xzf "$OFF_BIN"
  RUN chmod 755 "$DEST"/docker "$DEST"/dockerd "$DEST"/containerd "$DEST"/runc "$DEST"/ctr "$DEST"/docker-init "$DEST"/docker-proxy "$DEST"/containerd-shim-runc-v2 2>/dev/null || true
  for b in dockerd containerd runc ctr docker-init docker-proxy containerd-shim-runc-v2; do
    RUN ln -sf "$DEST/$b" "/usr/local/bin/$b"
  done
  RUN sh -c "printf '%s\n' '#!/bin/sh' '[ -x $DEST/docker ] || exit 0' 'if ! $DEST/docker info >/dev/null 2>&1; then' '  nohup $DEST/dockerd --iptables=false --ip6tables=false >/tmp/dockerd.log 2>&1 &' '  i=0; while [ \$i -lt 20 ]; do $DEST/docker info >/dev/null 2>&1 && break; sleep 1; i=\$((i+1)); done' 'fi' > /usr/local/libexec/cachywin-docker-ensure; chmod 755 /usr/local/libexec/cachywin-docker-ensure"
  RUN sh -c "printf '%s\n' '#!/bin/sh' '[ -x /usr/local/libexec/cachywin-docker-ensure ] && /usr/local/libexec/cachywin-docker-ensure' 'exec $DEST/docker \"\$@\"' > /usr/local/bin/docker; chmod 755 /usr/local/bin/docker"
  RUN sh -c "printf '%s\n' '[ -x /usr/local/libexec/cachywin-docker-ensure ] && /usr/local/libexec/cachywin-docker-ensure' > /etc/profile.d/cachywin-docker.sh; chmod 644 /etc/profile.d/cachywin-docker.sh"
  RUN /usr/local/libexec/cachywin-docker-ensure || true
  if [ -f "$OFF_IMG" ]; then
    RUN "$DEST/docker" image rm -f hello-world:latest 2>/dev/null || true
    RUN "$DEST/docker" import --change 'ENTRYPOINT ["/hello"]' "$OFF_IMG" hello-world:latest || true
  fi
  if id "$USER" >/dev/null 2>&1; then RUN usermod -aG docker "$USER" 2>/dev/null || true; fi
  RUN "$DEST/docker" --version || true
  echo "=== Docker Engine (offline bundle) pronto in WSL 2: usa 'docker run hello-world' ==="
  exit 0
fi

echo "Bundle offline assente: fallback online (apt)..."
RUN apt-get update
RUN apt-get install -y ca-certificates curl gnupg socat
RUN install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | RUN gpg --dearmor -o /etc/apt/keyrings/docker.gpg
RUN chmod a+r /etc/apt/keyrings/docker.gpg
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $VERSION_CODENAME stable" | RUN tee /etc/apt/sources.list.d/docker.list >/dev/null
RUN apt-get update
RUN apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
RUN usermod -aG docker "$USER" 2>/dev/null || true
RUN systemctl enable --now docker || true
echo "=== Docker Engine installato in WSL 2 ==="
echo "npiperelay.exe e' gia' in C:\Program Files\CachyWin\bin\npiperelay.exe per esporre il socket su Windows senza Docker Desktop."
