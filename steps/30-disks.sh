#!/usr/bin/env bash
# Disques simulés branchables à chaud (LIO / tcm_loop)
source "$REPO_DIR/lib/common.sh"; load_conf

install -m 644 "$REPO_DIR/systemd/nas-disks.service" /etc/systemd/system/
# On remplace le service de restauration LIO de Debian par le nôtre (ordre de démarrage maîtrisé)
systemctl disable rtslib-fb-targetctl.service target.service >/dev/null 2>&1 || true
systemctl daemon-reload
systemctl enable nas-disks >/dev/null 2>&1
nas-disks init
nas-disks list
