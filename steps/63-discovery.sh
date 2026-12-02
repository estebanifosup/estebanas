#!/usr/bin/env bash
# Découverte automatique sur le réseau local : Avahi (Linux/macOS) et wsdd (Windows)
source "$REPO_DIR/lib/common.sh"; load_conf; need_zt

apt_install avahi-daemon wsdd

sed -i "s/^#\?allow-interfaces=.*/allow-interfaces=$ZT_IF/" /etc/avahi/avahi-daemon.conf
cat > /etc/avahi/services/nas-nfs.service <<'EOS'
<?xml version="1.0" standalone='no'?>
<!DOCTYPE service-group SYSTEM "avahi-service.dtd">
<service-group>
  <name replace-wildcards="yes">%h - Public (NFS)</name>
  <service>
    <type>_nfs._tcp</type>
    <port>2049</port>
    <txt-record>path=/srv/nas/public</txt-record>
  </service>
</service-group>
EOS

echo "WSDD_PARAMS=\"-i $ZT_IF\"" > /etc/default/wsdd

systemctl enable avahi-daemon wsdd >/dev/null 2>&1
systemctl restart avahi-daemon wsdd
