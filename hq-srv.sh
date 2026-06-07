#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root
discover_interfaces

echo "Введите hostname: (hq-srv.au-team.irpo)"
read HOSTNAME
echo "Введите IP и префикс для LAN-интерфейса: (192.168.100.2/27)"
read LAN1_IP
echo "Введите маршрут для LAN-интерфейса: (default via 192.168.100.1)"
read LAN1_ROUTE

hostnamectl set-hostname $HOSTNAME

VLAN="$LAN1.100"

configure_eth_iface "$LAN1"
configure_vlan "$LAN1" "100" "$LAN1_IP" "$LAN1_ROUTE"

write_resolv "$VLAN" "nameserver 8.8.8.8" "nameserver 77.88.8.8"

restart_network

create_user "sshuser" "P@ssw0rd" "2026"

system_update

harden_ssh 2026 2 "sshuser"

apt-get update && install_packages dnsmasq

cat <<'EOF' > /etc/dnsmasq.conf
no-hosts
server=77.88.8.8
cache-size=1000
all-servers
no-negcache
interface=*
host-record=hq-rtr.au-team.irpo,192.168.100.1
host-record=hq-rtr.au-team.irpo,192.168.200.1
host-record=hq-rtr.au-team.irpo,192.168.99.1
host-record=hq-srv.au-team.irpo,192.168.100.2
host-record=hq-cli.au-team.irpo,192.168.200.2
address=/br-rtr.au-team.irpo/192.168.0.1
address=/br-srv.au-team.irpo/192.168.0.2
address=/docker.au-team.irpo/172.16.1.1
address=/web.au-team.irpo/172.16.2.1
EOF

systemctl enable --now dnsmasq.service

set_timezone
restart_network
configure_chrony "172.16.1.1"

exec bash
