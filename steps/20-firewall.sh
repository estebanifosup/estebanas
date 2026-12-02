#!/usr/bin/env bash
# Pare-feu : LOCAL = interface ZeroTier, DISTANT = IP publique
source "$REPO_DIR/lib/common.sh"; load_conf; need_zt

cat > "$NAS_ETC/firewall.nft" <<EOS
#!/usr/sbin/nft -f
# Généré par nas-lab. Table dédiée : jamais de "flush ruleset" (effacerait les règles Docker).
table inet nas
delete table inet nas
table inet nas {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    ct state invalid drop
    iif lo accept
    meta l4proto { icmp, ipv6-icmp } accept

    # LOCAL (ZeroTier) : SSH, SMB, NFSv4, wsdd, interface web, mDNS, WS-Discovery
    iifname "$ZT_IF" tcp dport { 22, 445, 2049, 5357, $WEB_PORT } accept
    iifname "$ZT_IF" udp dport { 3702, 5353 } accept

    # DISTANT (IP publique) : SSH/SFTP et ZeroTier
    tcp dport 22 accept
    udp dport 9993 accept
  }
  # Les ports publiés par Docker passent par FORWARD (DNAT), pas par input :
  # leur exposition est contrôlée par l'IP de liaison dans les fichiers compose.
}
EOS
nft -c -f "$NAS_ETC/firewall.nft"

install -m 644 "$REPO_DIR/systemd/nas-firewall.service" /etc/systemd/system/
systemctl disable nftables >/dev/null 2>&1 || true
systemctl daemon-reload
systemctl enable nas-firewall >/dev/null 2>&1
systemctl restart nas-firewall
log "Pare-feu actif : nft list table inet nas"
