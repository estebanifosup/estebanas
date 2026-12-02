#!/usr/bin/env bash
# NFSv4 (Linux) : seulement Public, seulement vers le réseau local
source "$REPO_DIR/lib/common.sh"; load_conf

apt_install nfs-kernel-server
install -d /etc/nfs.conf.d
cat > /etc/nfs.conf.d/nas.conf <<'EOS'
[nfsd]
vers3=n
EOS
# Data n'est PAS exporté : NFS en AUTH_SYS fait confiance aux UID du client,
# il ne peut donc pas garantir les droits de rocky et anne.
cat > /etc/exports <<EOS
/srv/nas/public  $ZT_SUBNET(rw,sync,all_squash,anonuid=65534,anongid=65534,no_subtree_check)
EOS
dropin nfs-server <<'EOS'
[Unit]
Requires=nas-storage.service
After=nas-storage.service
EOS
systemctl daemon-reload
systemctl enable nfs-server >/dev/null 2>&1
systemctl restart nfs-server
exportfs -ra
exportfs -v
