#!/bin/bash

if [[ $EUID -ne 0 ]]; then
	echo "Запусти от root" >&2
	exit 1
fi

# --- Input validation helpers ---
validate_ip_cidr() {
	local input="$1"
	if [[ ! "$input" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]]; then
		echo "Ошибка: неверный формат IP/prefix: $input" >&2
		exit 1
	fi
}

validate_route() {
	local input="$1"
	if [[ ! "$input" =~ ^default\ via\ [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
		echo "Ошибка: неверный формат маршрута: $input" >&2
		exit 1
	fi
}

validate_hostname() {
	local input="$1"
	if [[ ! "$input" =~ ^[a-zA-Z0-9._-]+$ ]]; then
		echo "Ошибка: неверный hostname: $input" >&2
		exit 1
	fi
}
# --------------------------------

ALL_IFACES=()
for iface in $(ls /sys/class/net | sort); do
	[[ "$iface" == "lo" ]] && continue
	ALL_IFACES+=("$iface")
done

LAN1="${ALL_IFACES[0]}"

echo "Введите hostname: (br-srv.au-team.irpo)"
read HOSTNAME
validate_hostname "$HOSTNAME"

echo "Введите IP и префикс для LAN-интерфейса: (192.168.0.2/28)"
read LAN_IP
validate_ip_cidr "$LAN_IP"

echo "Введите маршрут для LAN-интерфейса: (default via 192.168.0.1)"
read LAN_ROUTE
validate_route "$LAN_ROUTE"

hostnamectl set-hostname "$HOSTNAME"

mkdir -p "/etc/net/ifaces/$LAN1"

echo "$LAN_IP" > "/etc/net/ifaces/$LAN1/ipv4address"
echo "$LAN_ROUTE" > "/etc/net/ifaces/$LAN1/ipv4route"
echo "TYPE=eth" > "/etc/net/ifaces/$LAN1/options"
echo $'search au-team.irpo\nnameserver 192.168.100.2' > "/etc/net/ifaces/$LAN1/resolv.conf"
systemctl restart network

apt-get update && apt-get dist-upgrade -y

useradd sshuser -u 2026
echo "Введите пароль для пользователя sshuser:"
read -s SSHUSER_PASS
echo "sshuser:$SSHUSER_PASS" | chpasswd
unset SSHUSER_PASS
usermod -aG wheel sshuser
echo "sshuser ALL=(ALL:ALL) NOPASSWD: /usr/bin/systemctl, /usr/sbin/ip, /usr/sbin/iptables" > /etc/sudoers.d/sshuser

echo "Authorized access only" > /etc/openssh/banner
echo -e "Port 2026\nMaxAuthTries 2\nAllowUsers sshuser\nBanner /etc/openssh/banner\n" >> /etc/openssh/sshd_config
systemctl restart sshd.service


timedatectl set-timezone Asia/Vladivostok
systemctl restart network

sed -i "s/^pool/#pool/" /etc/chrony.conf
echo "server 172.16.2.1 iburst" >> /etc/chrony.conf
systemctl restart chronyd



exec bash
