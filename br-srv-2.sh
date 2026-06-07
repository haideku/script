#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root
discover_interfaces

mkdir -p /etc/net/$LAN1
mkdir -p /etc/net/$LAN2
