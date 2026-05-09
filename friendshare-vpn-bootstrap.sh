#!/bin/bash
set -e

##################################################
# FRIENDSHARE VPN SERVER BOOTSTRAP
#                                                                                                                                                   # Zero-trust:
#   Clients are not trusted.
#   Isolation must be enforced server-side.
##################################################

##################################################
# CONFIG
##################################################

FRIEND_WG_IFACE="wg1"
FRIEND_WG_PORT="51821"
FRIEND_WG_SERVER_IP="10.0.1.1/24"
FRIEND_WG_SUBNET="10.0.1.0/24"

TRUSTED_WG_IFACE="wg0"
TRUSTED_WG_PORT="51820"
TRUSTED_WG_SERVER_IP="10.0.0.1"
TRUSTED_WG_SUBNET="10.0.0.0/24"

ENABLE_IP_FORWARDING=false
APPLY_FIREWALL_RULES=false

WG_DIR="/etc/wireguard"

# Optional: prefill client peers now, or leave blank and add later.
USER0_PUBLIC_KEY=""
USER0_ALLOWED_IP="10.0.1.10/32"

USER1_PUBLIC_KEY=""
USER1_ALLOWED_IP="10.0.1.11/32"

##################################################
# CHECK ROOT
##################################################
                                                                                                                                                    if [ "$EUID" -ne 0 ]; then
  echo "Run as root or with sudo."
  exit 1
fi

##################################################
# INSTALL WIREGUARD IF NEEDED
##################################################

if ! command -v wg >/dev/null 2>&1; then
  apt-get update
  apt-get install -y wireguard wireguard-tools
fi

##################################################
# GENERATE SERVER KEYS
##################################################

mkdir -p "${WG_DIR}"
chmod 700 "${WG_DIR}"

if [ ! -f "${WG_DIR}/${FRIEND_WG_IFACE}_privatekey" ]; then
  wg genkey | tee "${WG_DIR}/${FRIEND_WG_IFACE}_privatekey" | wg pubkey > "${WG_DIR}/${FRIEND_WG_IFACE}_publickey"
  chmod 600 "${WG_DIR}/${FRIEND_WG_IFACE}_privatekey"
fi

SERVER_PRIVATE_KEY="$(cat "${WG_DIR}/${FRIEND_WG_IFACE}_privatekey")"
SERVER_PUBLIC_KEY="$(cat "${WG_DIR}/${FRIEND_WG_IFACE}_publickey")"

##################################################
# SAFETY CHECKS                                                                                                                                     ##################################################
##################################################

if ip link show "${FRIEND_WG_IFACE}" >/dev/null 2>&1; then
  echo "Interface ${FRIEND_WG_IFACE} already exists."
  echo "Stop it first if you intend to regenerate config:"
  echo "  systemctl stop wg-quick@${FRIEND_WG_IFACE}"
  exit 1
fi

if [ -f "${WG_DIR}/${FRIEND_WG_IFACE}.conf" ]; then
  cp "${WG_DIR}/${FRIEND_WG_IFACE}.conf" \
     "${WG_DIR}/${FRIEND_WG_IFACE}.conf.bak.$(date +%Y%m%d-%H%M%S)"
fi

##################################################
# GENERATE WG SERVER CONFIG
##################################################

cat > "${WG_DIR}/${FRIEND_WG_IFACE}.conf" <<EOF
[Interface]
PrivateKey = ${SERVER_PRIVATE_KEY}
Address = ${FRIEND_WG_SERVER_IP}
ListenPort = ${FRIEND_WG_PORT}
EOF

if [ -n "${USER0_PUBLIC_KEY}" ]; then
cat >> "${WG_DIR}/${WG_IFACE}.conf" <<EOF

[Peer]
# USER0
PublicKey = ${USER0_PUBLIC_KEY}
AllowedIPs = ${USER0_ALLOWED_IP}
EOF
fi

if [ -n "${USER1_PUBLIC_KEY}" ]; then
cat >> "${WG_DIR}/${FRIEND_WG_IFACE}.conf" <<EOF

[Peer]
# USER1                                                                                                                                             PublicKey = ${USER1_PUBLIC_KEY}
AllowedIPs = ${USER1_ALLOWED_IP}
EOF
fi

chmod 600 "${WG_DIR}/${FRIEND_WG_IFACE}.conf"

##################################################
# OPTIONAL IP FORWARDING
##################################################

if [ "${ENABLE_IP_FORWARDING}" = "true" ]; then
  cat > /etc/sysctl.d/99-friendshare-wg.conf <<EOF
net.ipv4.ip_forward=1
EOF
  sysctl --system >/dev/null
else
  echo "IP forwarding not enabled."
fi

##################################################
# FIREWALL FUNCTIONS
##################################################

print_firewall_rules() {
cat <<EOF

========================================
Suggested UFW Rules                                                                                                                                 ========================================

# Allow WireGuard listener
ufw allow ${FRIEND_WG_PORT}/udp

# Allow friendshare peers to talk to each other
ufw route allow in on ${FRIEND_WG_IFACE} out on ${FRIEND_WG_IFACE}

# Block friendshare VPN from routing into trusted VPN
ufw route deny in on ${FRIEND_WG_IFACE} out on ${TRUSTED_WG_IFACE} to ${TRUSTED_WG_SUBNET}

# Block friendshare clients from hitting this server's trusted VPN IP directly
ufw deny in on ${FRIEND_WG_IFACE} to ${TRUSTED_WG_SERVER_IP}

# Optional private LAN blocks
ufw route deny in on ${FRIEND_WG_IFACE} to 192.168.0.0/16
ufw route deny in on ${FRIEND_WG_IFACE} to 172.16.0.0/12

========================================
EOF
}

apply_firewall_rules() {
  if ! command -v ufw >/dev/null 2>&1; then
    echo "UFW not installed. Printing suggested rules instead."
    print_firewall_rules
    return
  fi

  ufw allow "${FRIEND_WG_PORT}/udp"

  ufw route allow in on "${FRIEND_WG_IFACE}" out on "${FRIEND_WG_IFACE}"

  if ip link show "${TRUSTED_WG_IFACE}" >/dev/null 2>&1; then
    ufw route deny in on "${FRIEND_WG_IFACE}" out on "${TRUSTED_WG_IFACE}" to "${TRUSTED_WG_SUBNET}"
    ufw deny in on "${FRIEND_WG_IFACE}" to "${TRUSTED_WG_SERVER_IP}"
  fi                                                                                                                                                
  # Always block routed private LAN ranges from friendshare VPN
  ufw route deny in on "${FRIEND_WG_IFACE}" to 192.168.0.0/16
  ufw route deny in on "${FRIEND_WG_IFACE}" to 172.16.0.0/12

  ufw reload || true
}

##################################################
# START WG
##################################################

systemctl enable --now "wg-quick@${FRIEND_WG_IFACE}"

##################################################
# FIREWALL
##################################################

if [ "${APPLY_FIREWALL_RULES}" = "true" ]; then
  apply_firewall_rules
else
  print_firewall_rules
fi


##################################################
# OUTPUT
##################################################

cat <<EOF

========================================
FriendShare VPN Server Bootstrap Complete
========================================

Interface:
${FRIEND_WG_IFACE}
                                                                                                                                                    Server VPN IP:
${FRIEND_WG_SERVER_IP}

Subnet:
${FRIEND_WG_SUBNET}

Listen port:
${FRIEND_WG_PORT}/udp

IP forwarding:
${ENABLE_IP_FORWARDING}

VPN Server public key:

${SERVER_PUBLIC_KEY}

VPN endpoint:

YOUR_SERVER_DOMAIN_OR_IP:${FRIEND_WG_PORT}

Config:

${WG_DIR}/${FRIEND_WG_IFACE}.conf

Client peer examples:

[Peer]
# USER0
PublicKey = USER0_PUBLIC_KEY
AllowedIPs = 10.0.1.10/32                                                                                                                           
[Peer]
# USER1
PublicKey = USER1_PUBLIC_KEY
AllowedIPs = 10.0.1.11/32

After manually adding peers:

systemctl restart wg-quick@${FRIEND_WG_IFACE}

##################################################
# ROUTER / PORT FORWARDING NOTE
##################################################

If this server is behind NAT/home internet:

Forward this UDP port on your router/firewall
to this machine:

${FRIEND_WG_PORT}/udp

Example:

Internet
  ->
Router Port Forward
  UDP ${FRIEND_WG_PORT}
  ->
VPN Host

Without port forwarding:
- external WireGuard clients cannot connect
- local/LAN clients may still work

========================================
EOF
