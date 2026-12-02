#!/usr/bin/env bash
# Accès DISTANT : SFTP chrooté (Public en lecture seule, Projets ; jamais Data) + durcissement SSH
source "$REPO_DIR/lib/common.sh"; load_conf

install -d -o root -g root -m 755 /srv/sftp

{
  echo "# Généré par nas-lab"
  if [[ -n $ADMIN_SSH_KEY ]]; then
    echo "PermitRootLogin no"
    echo "PasswordAuthentication no"
  fi
  cat <<'EOS'

Match Group sftp-nas
    ChrootDirectory /srv/sftp
    ForceCommand internal-sftp
    PasswordAuthentication yes
    AllowTcpForwarding no
    X11Forwarding no
    PermitTTY no

Match all
EOS
} > /etc/ssh/sshd_config.d/nas.conf

sshd -t
systemctl reload ssh
if [[ -n $ADMIN_SSH_KEY ]]; then
  warn "connexion root et mots de passe SSH désactivés : connecte-toi désormais en $ADMIN_USER (clé SSH)"
else
  warn "ADMIN_SSH_KEY vide : SSH n'a pas été durci (root et mots de passe toujours autorisés)"
fi
