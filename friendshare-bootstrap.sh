#!/bin/bash
set -e

##################################################
# CONFIG
##################################################

# This is your VPN address
CLIENT_WG_IP="10.0.1.10/32"

WG_SERVER_ENDPOINT="VPN_IP:51821"
WG_SERVER_PUBLIC_KEY="1111111111111111111111111111111111111111111="

# Optional now, add later if you do not have it yet.
FRIEND_SSH_PUBLIC_KEY="ssh-ed25519 111111111111111111111111111111111111111111111111111111111111111 friendshare"

APPDATA="/home/user/appdata/friendshare"
READONLY_PATH="/data/shared"
DROPBOX_PATH="/data/dropbox/friendshare"

WG_DIR="${APPDATA}/wg"
SSH_DIR="${APPDATA}/ssh"
SFTP_CONFIG_DIR="${APPDATA}/sftp/config"
FILEBROWSER_DB_DIR="${APPDATA}/filebrowser/database"
FILEBROWSER_CONFIG_DIR="${APPDATA}/filebrowser/config"

##################################################
# SETUP DIRS
##################################################

mkdir -p "${WG_DIR}"
mkdir -p "${SSH_DIR}"
mkdir -p "${SFTP_CONFIG_DIR}/ssh"
mkdir -p "${FILEBROWSER_DB_DIR}"
mkdir -p "${FILEBROWSER_CONFIG_DIR}"
mkdir -p "${DROPBOX_PATH}"

##################################################                                                                                         [57/1451]
# WG CLIENT KEYS
##################################################

if [ ! -f "${WG_DIR}/privatekey" ]; then
  wg genkey | tee "${WG_DIR}/privatekey" | wg pubkey > "${WG_DIR}/publickey"
  chmod 600 "${WG_DIR}/privatekey"
fi

WG_PRIVATE_KEY="$(cat "${WG_DIR}/privatekey")"
WG_PUBLIC_KEY="$(cat "${WG_DIR}/publickey")"

##################################################
# SSH KEY FOR THIS USER
##################################################

if [ ! -f "${SSH_DIR}/id_ed25519" ]; then
  ssh-keygen -t ed25519 -f "${SSH_DIR}/id_ed25519" -N "" -C "friendshare"
fi

SSH_PUBLIC_KEY="$(cat "${SSH_DIR}/id_ed25519.pub")"

##################################################
# AUTHORIZE FRIEND FOR YOUR SFTP SERVER
##################################################

if [ -n "${FRIEND_SSH_PUBLIC_KEY}" ]; then
  echo "${FRIEND_SSH_PUBLIC_KEY}" > "${SFTP_CONFIG_DIR}/ssh/authorized_keys"
  chmod 600 "${SFTP_CONFIG_DIR}/ssh/authorized_keys"
else
  touch "${SFTP_CONFIG_DIR}/ssh/authorized_keys"
  chmod 600 "${SFTP_CONFIG_DIR}/ssh/authorized_keys"
fi

##################################################
# WG CLIENT CONFIG
##################################################

cat > "${WG_DIR}/wg1.conf" <<EOF
[Interface]
PrivateKey = ${WG_PRIVATE_KEY}
Address = ${CLIENT_WG_IP}

[Peer]
PublicKey = ${WG_SERVER_PUBLIC_KEY}
Endpoint = ${WG_SERVER_ENDPOINT}
AllowedIPs = 10.0.1.0/24
PersistentKeepalive = 25
EOF

chmod 600 "${WG_DIR}/wg0.conf"

##################################################
# OUTPUT
##################################################

cat <<EOF

========================================
FriendShare Bootstrap Complete
========================================

Give this WG public key to the VPN server admin:

${WG_PUBLIC_KEY}

Give this SSH public key to the other person:
They will use it to allow your rclone/SFTP access:

${SSH_PUBLIC_KEY}
Your SFTP authorized_keys file:

${SFTP_CONFIG_DIR}/ssh/authorized_keys

Generated files:

${WG_DIR}/wg0.conf
${WG_DIR}/privatekey
${WG_DIR}/publickey

${SSH_DIR}/id_ed25519
${SSH_DIR}/id_ed25519.pub

Rclone will connect over SFTP to:

Host: 10.0.1.10 or 10.0.1.11
Port: 2222
User: shareuser
Key:  ${SSH_DIR}/id_ed25519

run the command to make it easier to access rclone

echo "alias docker-rclone='docker exec -it friendshare-rclone rclone'" >> ~/.bashrc
source ~/.bashrc

========================================
EOF
