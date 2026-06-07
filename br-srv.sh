#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root
discover_interfaces

echo "Введите hostname: (br-srv.au-team.irpo)"
read HOSTNAME
echo "Введите IP и префикс для LAN-интерфейса: (192.168.0.2/28)"
read LAN_IP
echo "Введите маршрут для LAN-интерфейса: (default via 192.168.0.1)"
read LAN_ROUTE

hostnamectl set-hostname $HOSTNAME

configure_eth_iface "$LAN1" "$LAN_IP" "$LAN_ROUTE"
write_resolv "$LAN1" "search au-team.irpo" "nameserver 192.168.100.2"

restart_network

system_update

create_user "sshuser" "P@ssw0rd" "2026"

harden_ssh 2026 2 "sshuser"

set_timezone
restart_network
configure_chrony "172.16.2.1"

exec bash
