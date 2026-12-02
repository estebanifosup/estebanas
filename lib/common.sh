# Fonctions communes aux étapes d'installation (à sourcer)
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export DEBIAN_FRONTEND=noninteractive
NAS_ETC=/etc/nas

log()  { printf '\033[1;34m[nas]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[nas] attention :\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[nas] erreur :\033[0m %s\n' "$*" >&2; exit 1; }

load_conf() {
  [[ -f $NAS_ETC/nas.conf ]] || die "$NAS_ETC/nas.conf introuvable (lance ./install.sh)"
  # shellcheck source=/dev/null
  source "$NAS_ETC/nas.conf"
  # shellcheck source=/dev/null
  if [[ -f $NAS_ETC/runtime.conf ]]; then source "$NAS_ETC/runtime.conf"; fi
}

need_zt() { [[ -n ${ZT_IF:-} ]] || die "interface ZeroTier inconnue : lance d'abord l'étape 10-zerotier"; }

apt_install() { apt-get install -y --no-install-recommends "$@"; }

# Nom de l'interface qui porte l'IP ZeroTier
zt_if() { ip -o -4 addr show | awk -v ip="$ZT_IP" '{split($4,a,"/"); if (a[1]==ip) {print $2; exit}}'; }

# Écrit un drop-in systemd : dropin <unité> <<EOF ... EOF
dropin() { install -d "/etc/systemd/system/$1.d"; cat > "/etc/systemd/system/$1.d/nas.conf"; }

# Demande un mot de passe (ou en génère un si pas de terminal) et l'écrit sur stdout
ask_pw() {
  local who=$1 p1 p2
  if [[ -t 0 ]]; then
    while :; do
      read -rsp "Mot de passe pour $who : " p1; echo >&2
      read -rsp "Confirmation : " p2; echo >&2
      [[ $p1 == "$p2" && ${#p1} -ge 8 ]] && break
      echo "Mots de passe différents ou trop courts (8 caractères minimum)." >&2
    done
  else
    p1=$(openssl rand -base64 15)
    ( umask 077; echo "$who : $p1" >> /root/nas-credentials.txt )
    warn "mot de passe généré pour $who (voir /root/nas-credentials.txt)"
  fi
  printf '%s\n' "$p1"
}
