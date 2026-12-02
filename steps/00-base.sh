#!/usr/bin/env bash
# Paquets de base, outils nas-*, sysctl, fail2ban
source "$REPO_DIR/lib/common.sh"; load_conf

apt-get update
apt_install ca-certificates curl gnupg openssl acl sudo fio nftables \
  targetcli-fb samba smbclient python3-systemd fail2ban
# Samba est configuré plus tard : on ne le laisse pas écouter d'ici là
systemctl stop smbd nmbd 2>/dev/null || true

hostnamectl set-hostname "$NAS_HOSTNAME"
grep -qw "$NAS_HOSTNAME" /etc/hosts || echo "127.0.1.1 $NAS_HOSTNAME" >> /etc/hosts

install -m 755 "$REPO_DIR"/bin/* /usr/local/sbin/

cat > /etc/sysctl.d/90-nas.conf <<'EOS'
# Permet à Docker et à l'interface web d'écouter sur l'IP ZeroTier avant qu'elle soit active
net.ipv4.ip_nonlocal_bind = 1
EOS
sysctl -q --system

cat > /etc/fail2ban/jail.d/nas.local <<'EOS'
[sshd]
enabled = true
backend = systemd
EOS
systemctl enable fail2ban >/dev/null 2>&1
systemctl restart fail2ban
