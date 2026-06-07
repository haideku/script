#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root
discover_interfaces

echo "Введите hostname: (br-rtr.au-team.irpo)"
read HOSTNAME

echo "Введите IP и префикс для LAN1-интерфейса (например 172.16.2.2/28):"
read LAN1_IP

echo "Введите IP и префикс для LAN2-интерфейса (например 192.168.0.1/28):"
read LAN2_IP

echo "Введите маршрут для LAN1-интерфейса (default via 172.16.2.1):"
read LAN1_ROUTE

hostnamectl set-hostname $HOSTNAME

configure_eth_iface "$LAN1" "$LAN1_IP" "$LAN1_ROUTE"
configure_eth_iface "$LAN2" "$LAN2_IP"

write_resolv "$LAN1" "nameserver	77.88.8.8" "nameserver	8.8.8.8"

enable_ip_forwarding

echo "Введите IP HQ-RTR для GRE туннеля (например 172.16.1.2):"
read HQ_IP

echo "Введите IP и префикс для GRE туннеля: (10.10.10.2/30)"
read GRE_IP

setup_gre_tunnel "gre1" "$LAN1_IP" "$HQ_IP" "$LAN1" "$GRE_IP"

restart_network

create_user "net_admin" "P@ssw0rd"

system_update
install_packages iptables

setup_nat_masquerade "$LAN1"

apt-get update
setup_frr_ospf

cat <<'EOF' > /etc/frr/frr.conf
frr default trditional
hostanem br-rtr.au-team.irpo
log file /var/log/frr/frr.log
no ipv6 forwarding
!
interface gre1
	ip ospf authentication message-digest
	ip ospf message-digest-key 1 md5 P@ssw0rd
	no ip ospf passive
exit
!
router ospf
	passive-interface default
	network 10.10.10.0/30 area 0
	network 192.168.0.0/29 area 0
exit
!
EOF

systemctl restart frr

set_timezone
restart_network
configure_chrony "172.16.2.1"

add_port_forward "$LAN1" 2026 "192.168.100.2:2026"
add_port_forward "$LAN1" 8080 "192.168.100.2:80"
save_iptables

exec bash
