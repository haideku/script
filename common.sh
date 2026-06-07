#!/bin/bash
# common.sh — Shared utility functions for network setup scripts
#
# Source this file at the top of each setup script:
#   SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
#   source "$SCRIPT_DIR/common.sh"

# -------------------------------------------------------------------
# require_root — Exit if not running as root
# -------------------------------------------------------------------
require_root() {
    if [[ $EUID -ne 0 ]]; then
        echo "Запусти от root" >&2
        exit 1
    fi
}

# -------------------------------------------------------------------
# discover_interfaces [EXCLUDE_IFACE...]
# Populates ALL_IFACES array with non-loopback network interfaces,
# optionally excluding specified interfaces (e.g. a WAN interface).
# Sets LAN1, LAN2 to first/second entries for convenience.
# -------------------------------------------------------------------
discover_interfaces() {
    local -a excludes=("$@")
    ALL_IFACES=()
    for iface in $(ls /sys/class/net | sort); do
        [[ "$iface" == "lo" ]] && continue
        local skip=false
        for ex in "${excludes[@]}"; do
            [[ "$iface" == "$ex" ]] && { skip=true; break; }
        done
        $skip && continue
        ALL_IFACES+=("$iface")
    done
    LAN1="${ALL_IFACES[0]:-}"
    LAN2="${ALL_IFACES[1]:-}"
}

# -------------------------------------------------------------------
# configure_eth_iface IFACE [IP] [ROUTE]
# Creates /etc/net/ifaces/<IFACE> with TYPE=eth and optional ip/route.
# -------------------------------------------------------------------
configure_eth_iface() {
    local iface="$1" ip="${2:-}" route="${3:-}"
    mkdir -p "/etc/net/ifaces/$iface"
    echo "TYPE=eth" > "/etc/net/ifaces/$iface/options"
    [[ -n "$ip" ]] && echo "$ip" > "/etc/net/ifaces/$iface/ipv4address"
    [[ -n "$route" ]] && echo "$route" > "/etc/net/ifaces/$iface/ipv4route"
}

# -------------------------------------------------------------------
# configure_vlan PARENT VID [IP] [ROUTE] [EXTRA_OPTIONS]
# Creates a VLAN sub-interface: /etc/net/ifaces/<PARENT>.<VID>
# EXTRA_OPTIONS are appended as additional lines in the options file.
# -------------------------------------------------------------------
configure_vlan() {
    local parent="$1" vid="$2" ip="${3:-}" route="${4:-}" extra="${5:-}"
    local vlan_iface="$parent.$vid"
    mkdir -p "/etc/net/ifaces/$vlan_iface"
    {
        echo "TYPE=vlan"
        echo "HOST=$parent"
        echo "VID=$vid"
        [[ -n "$extra" ]] && echo "$extra"
    } > "/etc/net/ifaces/$vlan_iface/options"
    [[ -n "$ip" ]] && echo "$ip" > "/etc/net/ifaces/$vlan_iface/ipv4address"
    [[ -n "$route" ]] && echo "$route" > "/etc/net/ifaces/$vlan_iface/ipv4route"
}

# -------------------------------------------------------------------
# write_resolv IFACE LINE1 [LINE2 ...]
# Writes a resolv.conf for the given interface directory.
# -------------------------------------------------------------------
write_resolv() {
    local iface="$1"; shift
    printf '%s\n' "$@" > "/etc/net/ifaces/$iface/resolv.conf"
}

# -------------------------------------------------------------------
# enable_ip_forwarding
# Enables net.ipv4.ip_forward in /etc/net/sysctl.conf
# -------------------------------------------------------------------
enable_ip_forwarding() {
    sed -i 's/^net\.ipv4\.ip_forward = 0/net.ipv4.ip_forward = 1/' /etc/net/sysctl.conf
    if ! grep -q '^net\.ipv4\.ip_forward = 1' /etc/net/sysctl.conf; then
        echo 'net.ipv4.ip_forward = 1' >> /etc/net/sysctl.conf
    fi
}

# -------------------------------------------------------------------
# create_user USERNAME PASSWORD [UID]
# Creates user, sets password, adds to wheel, grants NOPASSWD sudo.
# -------------------------------------------------------------------
create_user() {
    local username="$1" password="$2" uid="${3:-}"
    if [[ -n "$uid" ]]; then
        useradd "$username" -u "$uid"
    else
        useradd "$username"
    fi
    echo "$username:$password" | chpasswd
    usermod -aG wheel "$username"
    echo "$username ALL=(ALL:ALL) NOPASSWD: ALL" > "/etc/sudoers.d/$username"
}

# -------------------------------------------------------------------
# system_update
# Runs apt-get update && apt-get dist-upgrade -y
# -------------------------------------------------------------------
system_update() {
    apt-get update && apt-get dist-upgrade -y
}

# -------------------------------------------------------------------
# install_packages PKG1 [PKG2 ...]
# -------------------------------------------------------------------
install_packages() {
    apt-get install -y "$@"
}

# -------------------------------------------------------------------
# setup_nat_masquerade OUTGOING_IFACE
# Adds MASQUERADE rule, persists iptables, enables service.
# -------------------------------------------------------------------
setup_nat_masquerade() {
    local iface="$1"
    iptables -t nat -A POSTROUTING -o "$iface" -j MASQUERADE
    save_iptables
    systemctl enable --now iptables.service
}

# -------------------------------------------------------------------
# setup_source_nat SOURCE_NET OUTGOING_IFACE
# Adds source-based NAT MASQUERADE rule (does NOT save/enable).
# -------------------------------------------------------------------
setup_source_nat() {
    local source_net="$1" iface="$2"
    iptables -t nat -A POSTROUTING -s "$source_net" -o "$iface" -j MASQUERADE
}

# -------------------------------------------------------------------
# add_port_forward INCOMING_IFACE EXT_PORT DEST_IP:DEST_PORT
# Adds a DNAT PREROUTING rule for TCP port forwarding.
# -------------------------------------------------------------------
add_port_forward() {
    local iface="$1" ext_port="$2" destination="$3"
    iptables -t nat -A PREROUTING -i "$iface" -p tcp --dport "$ext_port" \
        -j DNAT --to-destination "$destination"
}

# -------------------------------------------------------------------
# save_iptables
# Persists current iptables rules to /etc/sysconfig/iptables
# -------------------------------------------------------------------
save_iptables() {
    iptables-save >> /etc/sysconfig/iptables
}

# -------------------------------------------------------------------
# setup_gre_tunnel NAME LOCAL_IP REMOTE_IP HOST_IFACE [GRE_IP]
# Configures a GRE tunnel interface under /etc/net/ifaces/<NAME>
# -------------------------------------------------------------------
setup_gre_tunnel() {
    local name="$1" local_ip="$2" remote_ip="$3" host_iface="$4" gre_ip="${5:-}"
    mkdir -p "/etc/net/ifaces/$name"
    {
        echo "TYPE=iptun"
        echo "TUNTYPE=gre"
        echo "TUNLOCAL=$local_ip"
        echo "TUNREMOTE=$remote_ip"
        echo "TUNOPTIONS='ttl 64'"
        echo "HOST=$host_iface"
    } > "/etc/net/ifaces/$name/options"
    [[ -n "$gre_ip" ]] && echo "$gre_ip" > "/etc/net/ifaces/$name/ipv4address"
}

# -------------------------------------------------------------------
# setup_frr_ospf
# Installs FRR, enables OSPF daemon, starts frr service.
# -------------------------------------------------------------------
setup_frr_ospf() {
    install_packages frr
    sed -i "s/ospfd=no/ospfd=yes/g" /etc/frr/daemons
    systemctl enable --now frr.service
}

# -------------------------------------------------------------------
# harden_ssh PORT MAX_AUTH_TRIES ALLOWED_USERS
# Writes SSH banner and appends hardened config, restarts sshd.
# -------------------------------------------------------------------
harden_ssh() {
    local port="$1" max_tries="$2" allowed_users="$3"
    echo "Authorized access only" > /etc/openssh/banner
    echo -e "Port $port\nMaxAuthTries $max_tries\nAllowUsers $allowed_users\nBanner /etc/openssh/banner\n" >> /etc/openssh/sshd_config
    systemctl restart sshd.service
}

# -------------------------------------------------------------------
# configure_chrony NTP_SERVER
# Disables default pools and sets a specific NTP server.
# -------------------------------------------------------------------
configure_chrony() {
    local server="$1"
    sed -i "s/^pool/#pool/" /etc/chrony.conf
    echo "server $server iburst" >> /etc/chrony.conf
    systemctl restart chronyd
}

# -------------------------------------------------------------------
# set_timezone [TZ]
# Sets the system timezone (default: Asia/Vladivostok).
# -------------------------------------------------------------------
set_timezone() {
    timedatectl set-timezone "${1:-Asia/Vladivostok}"
}

# -------------------------------------------------------------------
# restart_network
# Restarts the network service.
# -------------------------------------------------------------------
restart_network() {
    systemctl restart network
}
