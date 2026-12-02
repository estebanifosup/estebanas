#!/usr/bin/env bash
# Volume multi-disques (mdadm, btrfs ou zfs) monté sur /srv/nas
source "$REPO_DIR/lib/common.sh"; load_conf

case $STORAGE_TYPE in
  mdadm) apt_install mdadm; if [[ $FS_TYPE == xfs ]]; then apt_install xfsprogs; fi ;;
  btrfs) apt_install btrfs-progs ;;
  zfs)
    codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
    echo "deb http://deb.debian.org/debian $codename contrib" > /etc/apt/sources.list.d/nas-contrib.list
    apt-get update
    apt_install linux-headers-amd64 "linux-headers-$(uname -r)" zfs-dkms zfsutils-linux
    modprobe zfs
    ;;
esac

if [[ -f $NAS_ETC/storage.done ]]; then
  log "Volume déjà créé : création ignorée"
else
  nas-storage create
fi

install -m 644 "$REPO_DIR/systemd/nas-storage.service" /etc/systemd/system/
systemctl daemon-reload
systemctl enable nas-storage >/dev/null 2>&1
systemctl restart nas-storage
nas-storage status
