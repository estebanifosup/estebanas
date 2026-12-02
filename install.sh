#!/usr/bin/env bash
# install.sh — déploie le NAS complet, ou seulement certaines étapes.
#   ./install.sh                  toutes les étapes, dans l'ordre
#   ./install.sh 60-samba 61-nfs  seulement ces étapes
set -euo pipefail
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"; export REPO_DIR
# shellcheck source=lib/common.sh
source "$REPO_DIR/lib/common.sh"

[[ $EUID -eq 0 ]] || die "à lancer en root"
[[ -f $REPO_DIR/nas.conf ]] || die "copie nas.conf.example vers nas.conf et complète-le"

install -d -m 755 "$NAS_ETC"
install -m 644 "$REPO_DIR/nas.conf" "$NAS_ETC/nas.conf"
load_conf

[[ $ZT_NETWORK =~ ^[0-9a-f]{16}$ ]] || die "ZT_NETWORK invalide (16 caractères hexadécimaux)"
[[ $STORAGE_TYPE =~ ^(mdadm|btrfs|zfs)$ ]] || die "STORAGE_TYPE doit valoir mdadm, btrfs ou zfs"
(( NB_DISQUES >= 2 )) || die "NB_DISQUES doit être au moins 2"
[[ $ADMIN_USER =~ ^[a-z][a-z0-9_-]{2,31}$ ]] || die "ADMIN_USER invalide"

mapfile -t STEPS < <(cd "$REPO_DIR/steps" && ls -1 ./*.sh | sed 's|^\./||; s|\.sh$||' | sort)
(( $# )) && STEPS=("$@")

for s in "${STEPS[@]}"; do
  s=${s%.sh}
  [[ -f $REPO_DIR/steps/$s.sh ]] || die "étape inconnue : $s"
  log "===== $s ====="
  bash "$REPO_DIR/steps/$s.sh"
done
log "Terminé."
