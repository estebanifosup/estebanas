# nas-lab — NAS Linux et conteneurs, déployable en une commande

Déploie sur un VPS Debian (KVM) un NAS complet :

- **Stockage multi-disques** sur des disques SCSI simulés, branchables et débranchables à chaud (LIO / `tcm_loop`), avec mdadm, Btrfs ou ZFS au choix.
- **Partages** SMB (Windows et Linux), NFSv4 (Linux) et SFTP (accès distant), découverts automatiquement grâce à Avahi et wsdd.
- **Utilisateurs et permissions** par groupes, gérés par un outil en ligne de commande (`nas-users`) et par une interface web minimale qui ne fait qu'appeler cet outil.
- **Docker** avec WordPress + MariaDB (données sur le volume multi-disques), et le partage Public servi en lecture seule par Caddy.

## Démarrage rapide

```bash
git clone https://github.com/estebanifosup/estebanas.git
cd estebanas
cp nas.conf.example nas.conf
nano nas.conf            # au minimum : ZT_NETWORK, ZT_IP, STORAGE_TYPE, STORAGE_LEVEL
sudo ./install.sh
```

Pendant l'installation, le script :

1. affiche l'identifiant ZeroTier du serveur, qu'il faut **autoriser** dans `my.zerotier.com` en lui **attribuant l'IP** `ZT_IP` ;
2. demande les mots de passe d'`admin`, des utilisateurs initiaux et de l'interface web (sans terminal, ils sont générés dans `/root/nas-credentials.txt`).

Pour relancer seulement certaines étapes : `sudo ./install.sh 60-samba 63-discovery`.

**Prérequis.** Le VPS doit être en virtualisation KVM (`systemd-detect-virt` doit répondre `kvm`) et tourner sous Debian 12 ou 13. Il faut aussi un compte ZeroTier avec un réseau privé.

## Local et distant

| | Définition | Services |
|---|---|---|
| **Local** | client membre du réseau privé ZeroTier (interface `zt…`) | SMB, NFSv4, SSH, interface web, WordPress, découverte automatique |
| **Distant** | accès par l'IP publique du VPS | SSH/SFTP (chroot sans Data), Public en lecture seule via HTTP(S) |

ZeroTier émule un réseau Ethernet (couche 2) et transporte donc le multicast, nécessaire à la découverte automatique. WireGuard et Tailscale (couche 3) ne le font pas.

## Partages et droits

| Partage | Local | Distant | Accès |
|---|---|---|---|
| Public | SMB invité et NFS, lecture/écriture | SFTP et HTTP(S), lecture seule, anonyme en HTTP | tout le monde |
| Data | SMB authentifié | **inaccessible** | `nas-data-rw` : lecture/écriture, `nas-data-ro` : lecture |
| Projets | SMB authentifié | SFTP | `nas-projets` : lecture/écriture |

Les droits sont portés par des **groupes**, appliqués à la fois par Samba et par les ACL du système de fichiers. Gérer les accès d'un utilisateur revient donc à gérer ses groupes, en CLI ou dans le web.

## Les étapes

| Étape | Rôle |
|---|---|
| `00-base` | paquets, outils `nas-*`, sysctl, fail2ban |
| `10-zerotier` | réseau local, IP fixe `ZT_IP` |
| `20-firewall` | nftables : table dédiée `inet nas`, local ≠ distant |
| `30-disks` | disques simulés (`nas-disks`) |
| `40-storage` | volume multi-disques sur `/srv/nas` (`nas-storage`) |
| `50-users` | groupes, admin, arborescence, ACL, utilisateurs initiaux |
| `60-samba` | partages SMB, local uniquement |
| `61-nfs` | export NFSv4 de Public vers le réseau local |
| `62-sftp` | SFTP chrooté et durcissement SSH |
| `63-discovery` | Avahi (Linux) et wsdd (Windows) |
| `70-docker` | Docker Engine + Compose (dépôt officiel) |
| `71-apps` | WordPress + MariaDB (local), Caddy pour Public (distant) |
| `80-web` | interface web de gestion des utilisateurs (local) |

Ordre de démarrage garanti par systemd : `nas-disks` → `nas-storage` → `smbd`, `nfs-server` et `docker`.

## Outils en ligne de commande

```text
nas-disks   init | list | dev N | by-id N | unplug N | plug N | replace N
nas-storage create | mount | status | rebuild N
nas-users   list [--json] | show U | add U | passwd U | del U | grant U ACCES | revoke U ACCES
            (ACCES = data-rw | data-ro | projets ; mot de passe lu sur l'entrée standard)
```

Les journaux sont dans `/var/log/nas-disks.log` (disques et volume, horodatés) et `/var/log/nas-users.log` (comptes).

## Interface web

Elle est accessible à `http://<ZT_IP>:<WEB_PORT>`, **uniquement depuis le réseau ZeroTier**, dont le trafic est chiffré de bout en bout. Elle ne contient aucune logique : chaque action appelle `nas-users` via `sudo`, avec une liste d'arguments et jamais de shell.

Mesures de sécurité :

- le service tourne sous l'utilisateur `nasweb`, dont le seul droit sudo est `/usr/local/sbin/nas-users` ;
- les entrées sont validées dans le web **et** dans `nas-users` ;
- les comptes root, admin et système sont protégés ;
- les mots de passe passent par stdin, jamais en argument (sinon ils seraient visibles dans `ps`) ;
- les sessions sont protégées par jeton CSRF, cookie `SameSite=Strict` et expiration après 30 minutes.

## Tester le retrait à chaud d'un disque

```bash
# Terminal 1 : dmesg -w        Terminal 2 : watch -n1 nas-storage status
cd /srv/nas/public && fio --name=ref --rw=read --bs=1M --size=1G --runtime=30 --time_based
sha256sum fichiers-de-test/* > /root/avant.sha256

nas-disks unplug 2                 # retrait brutal
nas-storage status                 # mode dégradé ?
fio --name=degrade --rw=read --bs=1M --size=1G --runtime=30 --time_based
sha256sum -c /root/avant.sha256

nas-disks replace 2                # disque neuf et vide
nas-storage rebuild 2              # reconstruction, durée mesurée dans le journal
sha256sum -c /root/avant.sha256
```

Pour un niveau sans redondance (RAID 0, `single`, `stripe`), `rebuild` refuse : les données sont perdues, et c'est le comportement attendu.

## Validation (extraits)

```bash
smbclient //ZT_IP/Data -U anne -c 'put /etc/hostname test'   # → NT_STATUS_ACCESS_DENIED
smbclient -L //ZT_IP -N                                       # anonyme : seul Public est accessible
nmap -p 22,445,2049,3306,8080,8090 IP_PUBLIQUE                # depuis l'extérieur : seul 22 est ouvert
curl -I http://ZT_IP:8080   # (local) → 200      curl -I http://IP_PUBLIQUE:8080 → échec
avahi-browse -art           # découverte depuis un client Linux du réseau ZeroTier
```

Sur le client Windows, mets la carte ZeroTier en profil **Privé** et active la **découverte réseau**. Windows 11 bloque par défaut l'accès invité SMB : fais la démonstration anonyme depuis Linux, ou ajuste la stratégie Windows.

## Limites

- Les disques simulés partagent le même support physique : les mesures de performance sont relatives, pas absolues.
- La découverte automatique et l'accès local dépendent du service ZeroTier.
- NFS en `AUTH_SYS` n'authentifie pas les utilisateurs, c'est pourquoi seul Public est exporté.
- Un nouveau partage se crée en éditant `steps/60-samba.sh` et `steps/50-users.sh` : c'est un choix assumé, puisque seuls les accès changent au quotidien.
