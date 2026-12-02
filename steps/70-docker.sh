#!/usr/bin/env bash
# Docker Engine + Compose (dépôt officiel Docker)
source "$REPO_DIR/lib/common.sh"; load_conf

if ! command -v docker >/dev/null; then
  codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $codename stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update
  apt_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

install -d /etc/docker
cat > /etc/docker/daemon.json <<'EOS'
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
EOS
# Docker ne démarre jamais avant le volume (sinon il créerait des dossiers vides sur le disque système)
dropin docker <<'EOS'
[Unit]
Requires=nas-storage.service
After=nas-storage.service zerotier-one.service
EOS
systemctl daemon-reload
systemctl enable docker >/dev/null 2>&1
systemctl restart docker

# Seul admin gère les conteneurs (le groupe docker équivaut à root)
usermod -aG docker "$ADMIN_USER"
