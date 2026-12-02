#!/usr/bin/env bash
# SMB (Windows + Linux), uniquement sur le réseau local
source "$REPO_DIR/lib/common.sh"; load_conf; need_zt

[[ -f /etc/samba/smb.conf.orig ]] || cp /etc/samba/smb.conf /etc/samba/smb.conf.orig
cat > /etc/samba/smb.conf <<EOS
# Généré par nas-lab
[global]
   server role = standalone server
   workgroup = WORKGROUP
   server string = NAS %h
   # LOCAL uniquement : jamais exposé sur l'IP publique
   interfaces = lo $ZT_IF
   bind interfaces only = yes
   # NetBIOS/SMB1 obsolètes : la découverte passe par wsdd et Avahi
   disable netbios = yes
   smb ports = 445
   server min protocol = SMB2_10
   # Accès invité (anonyme) : seulement là où "guest ok = yes"
   map to guest = Bad User
   guest account = nobody
   multicast dns register = yes
   load printers = no
   printing = bsd
   printcap name = /dev/null
   disable spoolss = yes
   log file = /var/log/samba/log.%m
   max log size = 1000
   logging = file

[Public]
   comment = Partage public
   path = /srv/nas/public
   guest ok = yes
   read only = no
   force user = nobody
   force group = nogroup
   create mask = 0664
   directory mask = 2775

[Data]
   comment = Données (rocky : lecture/écriture, anne : lecture seule)
   path = /srv/nas/data
   valid users = @nas-data-rw @nas-data-ro
   read only = yes
   write list = @nas-data-rw
   inherit acls = yes

[Projets]
   comment = Applications conteneurisées
   path = /srv/nas/projets
   valid users = @nas-projets
   read only = no
   force group = nas-projets
   inherit acls = yes
   create mask = 0664
   directory mask = 2775
EOS
testparm -s >/dev/null

dropin smbd <<'EOS'
[Unit]
Requires=nas-storage.service
After=nas-storage.service zerotier-one.service
[Service]
ExecStartPre=/usr/local/sbin/nas-wait-zt
EOS
systemctl daemon-reload
systemctl disable --now nmbd >/dev/null 2>&1 || true
systemctl enable smbd >/dev/null 2>&1
systemctl restart smbd
