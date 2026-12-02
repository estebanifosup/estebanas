#!/usr/bin/env bash
# Réseau LOCAL : ZeroTier (réseau Ethernet virtuel, transporte le multicast)
source "$REPO_DIR/lib/common.sh"; load_conf

if ! command -v zerotier-cli >/dev/null; then
  log "Installation de ZeroTier (script officiel, signature GPG vérifiée)"
  curl -fsSL 'https://raw.githubusercontent.com/zerotier/ZeroTierOne/main/doc/contact%40zerotier.com.gpg' | gpg --import
  script=$(curl -fsSL https://install.zerotier.com/ | gpg --decrypt 2>/dev/null) \
    || die "signature du script ZeroTier invalide"
  bash <<< "$script"
fi
systemctl enable --now zerotier-one
sleep 2
zerotier-cli join "$ZT_NETWORK" >/dev/null

if [[ -z $(zt_if) ]]; then
  node=$(zerotier-cli info | awk '{print $3}')
  log "Dans https://my.zerotier.com, réseau $ZT_NETWORK :"
  log "  1) autorise le membre $node"
  log "  2) attribue-lui l'IP fixe $ZT_IP"
  log "En attente (10 min max)..."
  for _ in $(seq 1 120); do [[ -n $(zt_if) ]] && break; sleep 5; done
fi
ifname=$(zt_if); [[ -n $ifname ]] || die "IP $ZT_IP toujours absente"
printf 'ZT_IF=%s\n' "$ifname" > "$NAS_ETC/runtime.conf"
log "Réseau local prêt : $ifname ($ZT_IP)"
