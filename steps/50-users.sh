#!/usr/bin/env bash
# Groupes d'accès, compte admin, arborescence, ACL, utilisateurs initiaux
source "$REPO_DIR/lib/common.sh"; load_conf
mountpoint -q /srv/nas || die "/srv/nas n'est pas monté (étape 40-storage)"

for g in nas-users nas-data-rw nas-data-ro nas-projets sftp-nas; do groupadd -f "$g"; done

# ---- admin : administrateur système, accès complet ----
if ! id "$ADMIN_USER" >/dev/null 2>&1; then
  useradd -m -s /bin/bash -U "$ADMIN_USER"
  pw=$(ask_pw "$ADMIN_USER (Linux + Samba)")
  printf '%s:%s\n' "$ADMIN_USER" "$pw" | chpasswd
  printf '%s\n%s\n' "$pw" "$pw" | smbpasswd -s -a "$ADMIN_USER" >/dev/null
fi
usermod -aG sudo,nas-data-rw,nas-projets "$ADMIN_USER"
if [[ -n $ADMIN_SSH_KEY ]]; then
  home=$(getent passwd "$ADMIN_USER" | cut -d: -f6)
  install -d -m 700 -o "$ADMIN_USER" -g "$ADMIN_USER" "$home/.ssh"
  touch "$home/.ssh/authorized_keys"
  grep -qxF "$ADMIN_SSH_KEY" "$home/.ssh/authorized_keys" || echo "$ADMIN_SSH_KEY" >> "$home/.ssh/authorized_keys"
  chown "$ADMIN_USER:$ADMIN_USER" "$home/.ssh/authorized_keys"; chmod 600 "$home/.ssh/authorized_keys"
fi

# ---- arborescence et permissions (dernière ligne de défense, quel que soit le protocole) ----
install -d /srv/nas/public /srv/nas/data /srv/nas/projets

chown nobody:nogroup /srv/nas/public
chmod 2775 /srv/nas/public

chown root:root /srv/nas/data
chmod 0770 /srv/nas/data
setfacl -m  g:nas-data-rw:rwx,g:nas-data-ro:rx /srv/nas/data
setfacl -dm g:nas-data-rw:rwx,g:nas-data-ro:rx /srv/nas/data

chown root:nas-projets /srv/nas/projets
chmod 2770 /srv/nas/projets
setfacl -dm g:nas-projets:rwx /srv/nas/projets

nas-storage mount   # montages du chroot SFTP

# ---- utilisateurs initiaux ----
for entry in $INIT_ACCESS; do
  u=${entry%%:*}; acc=${entry#*:}
  if ! id "$u" >/dev/null 2>&1; then
    ask_pw "$u" | nas-users add "$u"
  fi
  IFS=, read -ra list <<< "$acc"
  for a in "${list[@]}"; do
    if [[ -n $a ]]; then nas-users grant "$u" "$a"; fi
  done
done
nas-users list
