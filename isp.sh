#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root

WAN=$(ip route show default 2>/dev/null | awk '{print $5; exit}') || true
if [[ -z "$WAN" ]]; then
	WAN=$(ip -o link show up | awk -F': ' '{print $2}' | grep -v lo | head -1)
fi

discover_interfaces "$WAN"

echo "Введите hostname: (ISP)"
read HOSTNAME

echo "Введите IP и префикс для LAN1-интерфейса (например 172.16.1.1/28):"
read LAN1_IP

echo "Введите IP и префикс для LAN2-интерфейса (например 172.16.2.1/28):"
read LAN2_IP

echo "Введите маршрут для LAN1-интерфейса (default via 172.16.1.2):"
read LAN1_ROUTE

echo "Введите маршрут для LAN2-интерфейса (default via 172.16.2.2):"
read LAN2_ROUTE

echo "Введите подсеть для iptables (172.16.1.0/28):"
read LAN1_NET

echo "Введите подсеть для iptables (172.16.2.0/28):"
read LAN2_NET

hostnamectl set-hostname $HOSTNAME

mkdir -p "/etc/net/ifaces/$WAN"
echo "TYPE=eth" > /etc/net/ifaces/$WAN/options
echo "BOOTPROTO=dhcp" >> /etc/net/ifaces/$WAN/options
echo "ONBOOT=yes" >> /etc/net/ifaces/$WAN/options

cat "/etc/net/ifaces/$WAN/options"

configure_eth_iface "$LAN1" "$LAN1_IP" "$LAN1_ROUTE"
configure_eth_iface "$LAN2" "$LAN2_IP" "$LAN2_ROUTE"

write_resolv "$WAN" "nameserver	8.8.8.8"

system_update
install_packages iptables

setup_source_nat "$LAN1_NET" "$WAN"
setup_source_nat "$LAN2_NET" "$WAN"

save_iptables
systemctl enable --now iptables.service

iptables -t nat -L -n -v

enable_ip_forwarding
restart_network

sysctl net.ipv4.ip_forward

ip link set "$LAN1" down
ip link set "$LAN2" down

ping -c4 8.8.8.8

ip link set "$LAN1" up
ip link set "$LAN2" up

exec bash
