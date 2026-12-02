#!/usr/bin/env bash
# Applications : WordPress + MariaDB (local) et Public en lecture seule et anonyme (distant)
source "$REPO_DIR/lib/common.sh"; load_conf

P=/srv/nas/projets

# ---- WordPress + MariaDB : LOCAL uniquement (lié à l'IP ZeroTier) ----
install -d -o root -g nas-projets -m 2770 "$P/wordpress"
install -m 664 -o root -g nas-projets "$REPO_DIR/apps/wordpress/compose.yaml" "$P/wordpress/compose.yaml"
env="$P/wordpress/.env"
if [[ ! -f $env ]]; then
  ( umask 077
    printf 'DB_PASSWORD=%s\nDB_ROOT_PASSWORD=%s\n' "$(openssl rand -hex 16)" "$(openssl rand -hex 16)" > "$env" )
fi
sed -i '/^BIND_IP=/d; /^APP_PORT=/d' "$env"
printf 'BIND_IP=%s\nAPP_PORT=%s\n' "$ZT_IP" "$APP_PORT" >> "$env"
chown root:root "$env"; chmod 600 "$env"
( cd "$P/wordpress" && docker compose up -d )

# ---- Public en lecture seule et anonyme, pour l'accès DISTANT (Caddy) ----
install -d -o root -g nas-projets -m 2770 "$P/public-web"
if [[ -n $PUBLIC_DOMAIN ]]; then
  site="$PUBLIC_DOMAIN"; ports=$'      - "80:80"\n      - "443:443"'
else
  site=":80"; ports='      - "80:80"'
fi
cat > "$P/public-web/Caddyfile" <<EOS
$site {
	root * /srv/public
	file_server browse
}
EOS
cat > "$P/public-web/compose.yaml" <<EOS
# Généré par nas-lab : partage Public servi en lecture seule, sans authentification
name: public-web
services:
  caddy:
    image: caddy:2.10
    restart: unless-stopped
    ports:
$ports
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - /srv/nas/public:/srv/public:ro
      - ./data:/data
EOS
chgrp nas-projets "$P/public-web/Caddyfile" "$P/public-web/compose.yaml"
( cd "$P/public-web" && docker compose up -d )
docker ps --format 'table {{.Names}}\t{{.Ports}}'
