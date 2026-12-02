#!/usr/bin/env bash
# Interface web de gestion des utilisateurs (appelle uniquement nas-users), LOCAL uniquement
source "$REPO_DIR/lib/common.sh"; load_conf

apt_install python3-flask python3-waitress

id nasweb >/dev/null 2>&1 || useradd -r -U -M -d /nonexistent -s /usr/sbin/nologin nasweb
install -d -m 755 /opt/nas-web
install -m 644 "$REPO_DIR/web/app.py" /opt/nas-web/app.py

# Seul droit de l'application : lancer nas-users en root
echo "nasweb ALL=(root) NOPASSWD: /usr/local/sbin/nas-users" > /etc/sudoers.d/nas-web
chmod 440 /etc/sudoers.d/nas-web
visudo -cf /etc/sudoers.d/nas-web >/dev/null

if [[ ! -f $NAS_ETC/web.auth ]]; then
  ask_pw "l'interface web ($ADMIN_USER)" | python3 -c \
    'import sys; from werkzeug.security import generate_password_hash as h; print(h(sys.stdin.readline().rstrip("\n")))' \
    > "$NAS_ETC/web.auth"
fi
[[ -f $NAS_ETC/web.secret ]] || openssl rand -hex 32 > "$NAS_ETC/web.secret"
chown root:nasweb "$NAS_ETC/web.auth" "$NAS_ETC/web.secret"
chmod 640 "$NAS_ETC/web.auth" "$NAS_ETC/web.secret"

cat > /etc/systemd/system/nas-web.service <<EOS
[Unit]
Description=NAS - interface web de gestion des utilisateurs
After=network-online.target zerotier-one.service
Wants=network-online.target

[Service]
User=nasweb
Group=nasweb
Environment=ZT_IP=$ZT_IP
Environment=WEB_PORT=$WEB_PORT
Environment=NAS_ADMIN=$ADMIN_USER
ExecStartPre=/usr/local/sbin/nas-wait-zt
ExecStart=/usr/bin/python3 /opt/nas-web/app.py
Restart=on-failure
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
EOS
systemctl daemon-reload
systemctl enable nas-web >/dev/null 2>&1
systemctl restart nas-web
log "Interface web : http://$ZT_IP:$WEB_PORT (depuis le réseau ZeroTier)"
