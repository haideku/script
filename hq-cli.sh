#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root
discover_interfaces

echo "Введите hostname: (hq-cli.au-team.irpo)"
read HOSTNAME

hostnamectl set-hostname $HOSTNAME

configure_eth_iface "$LAN1"
configure_vlan "$LAN1" "200" "" "" "BOOTPROTO=dhcp"

set_timezone
restart_network

system_update

configure_chrony "172.16.1.1"

echo "172.16.1.1 web.au-team.irpo" >> /etc/hosts
echo "172.16.2.1 docker.au-team.irpo" >> /etc/hosts

exec bash
