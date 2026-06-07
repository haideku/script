#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root
discover_interfaces

VLAN_PARENT="$LAN2"

VLAN_LIST=(
    "100:192.168.100.1/27"
    "200:192.168.200.1/24"
    "999:192.168.99.1/29"
)

echo "Введите hostname: (hq-rtr.au-team.irpo)"
read HOSTNAME

echo "Введите IP и префикс для LAN1-интерфейса (например 172.16.1.2/28):"
read LAN1_IP

echo "Введите маршрут для LAN1-интерфейса (default via 172.16.1.1):"
read LAN1_ROUTE

hostnamectl set-hostname $HOSTNAME

configure_eth_iface "$LAN1" "$LAN1_IP" "$LAN1_ROUTE"
configure_eth_iface "$LAN2"

write_resolv "$LAN1" "nameserver	77.88.8.8" "nameserver	8.8.8.8"

for entry in "${VLAN_LIST[@]}"; do
    vid="${entry%%:*}"
    ip_cidr="${entry##*:}"
    configure_vlan "$VLAN_PARENT" "$vid" "$ip_cidr"
done

write_resolv "$VLAN_PARENT.100" "search	au-team.irpo" "nameserver	192.168.100.2"

enable_ip_forwarding
restart_network

create_user "net_admin" "P@ssw0rd"

system_update
install_packages iptables

setup_nat_masquerade "$LAN1"

echo "Введите IP br-rtr для gre туннеля: (172.16.2.2)"
read BR_IP

echo "Введите IP и префикс для gre туннеля: (10.10.10.1/30)"
read GRE_IP

setup_gre_tunnel "gre1" "$LAN1_IP" "$BR_IP" "$LAN1" "$GRE_IP"

restart_network

setup_frr_ospf

cat <<'EOF' > /etc/frr/frr.conf

frr default trditional
hostanem hq-rtr.au-team.irpo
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
	network 192.168.99.0/29 area 0
	network 192.168.100.0/27 area 0
	network 192.168.200.0/24 area 0
exit
!

EOF

systemctl restart frr

apt-get update && install_packages dhcp-server

sed -i "s/DHCPDARGS=/DHCPDARGS='$VLAN_PARENT.200'/g" /etc/susconfig/dhcpd
cat <<'EOF' > /etc/dhcp/dhcp.conf
option domain-name "au-team.irpo";
option domain-name-servers 192.168.100.2;
default-lease-time 6000;
max-lease-time 72000;
authoritative;
subnet 192.168.200.0 netmask 255.255.255.0 {
	range 192.168.200.2 192.168.200.254;
	option routers 192.168.200.1;
}
EOF

systemctl enable --now dhcpd.service

set_timezone
restart_network
configure_chrony "172.16.1.1"

add_port_forward "$LAN1" 2026 "192.168.100.2:2026"
add_port_forward "$LAN1" 8080 "192.168.100.2:80"
save_iptables

exec bash
