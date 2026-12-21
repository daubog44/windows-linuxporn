#!/bin/sh
# CachyWin v36 — configura la distro WSL2 offline: Docker Engine statico + immagine hello-world.
# v36 final fixes 8: scritture atomiche (tmp + mv + sync) perche' subito dopo `wsl --import` un arresto
# brusco poteva lasciare file a 0 byte (wrapper/docker vuoti -> "Exec format error").
set -e
DEST=/usr/local/libexec/cachywin-docker
SRC=/mnt/c/ProgramData/CachyWin/WSL
mkdir -p /usr/local/bin /usr/local/libexec /etc/sudoers.d /etc/profile.d
rm -f /usr/local/bin/docker-bin

if [ -f "$SRC/docker.tgz" ]; then
  TMP=$(mktemp -d /usr/local/libexec/.cw-docker.XXXXXX)
  tar -C "$TMP" --strip-components=1 -xzf "$SRC/docker.tgz"
  chmod 755 "$TMP"/docker "$TMP"/dockerd "$TMP"/containerd "$TMP"/runc "$TMP"/ctr "$TMP"/docker-init "$TMP"/docker-proxy "$TMP"/containerd-shim-runc-v2 2>/dev/null || true
  if [ ! -x "$TMP/docker" ] || [ ! -x "$TMP/dockerd" ]; then
    echo "docker extract failed" >&2
    rm -rf "$TMP"
    exit 1
  fi
  rm -rf "$DEST.old"
  if [ -d "$DEST" ]; then mv "$DEST" "$DEST.old"; fi
  mv "$TMP" "$DEST"
  rm -rf "$DEST.old"
  for b in dockerd containerd runc ctr docker-init docker-proxy containerd-shim-runc-v2; do
    [ -x "$DEST/$b" ] && ln -sf "$DEST/$b" "/usr/local/bin/$b"
  done
  # wrapper: ogni invocazione di `docker` avvia il daemon se non e' attivo (funziona anche con `wsl -e docker ...`)
  cat > "$DEST/.ensure.tmp" <<EOF
#!/bin/sh
[ -x $DEST/docker ] || exit 0
if ! $DEST/docker info >/dev/null 2>&1; then
  nohup $DEST/dockerd --iptables=false --ip6tables=false >/tmp/dockerd.log 2>&1 &
  i=0; while [ \$i -lt 20 ]; do $DEST/docker info >/dev/null 2>&1 && break; sleep 1; i=\$((i+1)); done
fi
EOF
  chmod 755 "$DEST/.ensure.tmp"
  mv -f "$DEST/.ensure.tmp" /usr/local/libexec/cachywin-docker-ensure
  cat > "$DEST/.wrapper.tmp" <<EOF
#!/bin/sh
[ -x /usr/local/libexec/cachywin-docker-ensure ] && /usr/local/libexec/cachywin-docker-ensure
exec $DEST/docker "\$@"
EOF
  chmod 755 "$DEST/.wrapper.tmp"
  mv -f "$DEST/.wrapper.tmp" /usr/local/bin/docker
  printf '%s\n' '[ -x /usr/local/libexec/cachywin-docker-ensure ] && /usr/local/libexec/cachywin-docker-ensure' > "$DEST/.profile.tmp"
  chmod 644 "$DEST/.profile.tmp"
  mv -f "$DEST/.profile.tmp" /etc/profile.d/cachywin-docker.sh
  /usr/local/libexec/cachywin-docker-ensure
  sync
fi
if [ -f "$SRC/hello-world.tar" ] && "$DEST/docker" info >/dev/null 2>&1; then
  "$DEST/docker" image rm -f hello-world:latest >/dev/null 2>&1 || true
  "$DEST/docker" import --change 'ENTRYPOINT ["/hello"]' "$SRC/hello-world.tar" hello-world:latest >/dev/null 2>&1 || true
fi
if ! id cachy >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G sudo cachy 2>/dev/null || useradd -m -s /bin/bash cachy 2>/dev/null || true
fi
echo 'cachy ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/.cachy.tmp 2>/dev/null || true
mv -f /etc/sudoers.d/.cachy.tmp /etc/sudoers.d/cachy 2>/dev/null || true
getent group docker >/dev/null 2>&1 || groupadd docker 2>/dev/null || true
usermod -aG docker cachy 2>/dev/null || true
# default user = root (distro importata): wsl -e docker funziona senza sudo
printf '%s\n' '[boot]' 'systemd=true' '' '[automount]' 'enabled=true' 'options="metadata,umask=22,fmask=11"' '' '[interop]' 'enabled=true' 'appendWindowsPath=true' > /etc/.wsl.conf.tmp
mv -f /etc/.wsl.conf.tmp /etc/wsl.conf
sync
exit 0
