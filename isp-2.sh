#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

require_root

configure_chrony "ntp0.ntp-servers.net"
# Append additional chrony directives beyond what configure_chrony sets
sed -i '/^server ntp0.ntp-servers.net/s/$/ prefer minstratum 4/' /etc/chrony.conf
echo "local stratum 5" >> /etc/chrony.conf
echo "allow 0.0.0.0/0" >> /etc/chrony.conf
systemctl restart chronyd

system_update
install_packages apache2-htpasswd nginx

cat <<'EOF' > /etc/nginx/sites-available.d/default.conf
server {
  listen 80;
  server_name web.au-team.irpo;
  location / {
    proxy_pass http://172.16.1.2:8080;
    auth_basic "Restricted area";
    auth_basic_user_file /etc/nginx/.htpasswd;
  }
}

server {
  listen 80;
  server_name docker.au-team.irpo;
  location / {
    proxy_pass http://172.16.2.2:8080;
  }
}
EOF

ln -s /etc/nginx/sites-available.d/default.conf /etc/nginx/sites-enabled.d/
systemctl enable --now nginx

echo "Введите пароль для WEB"
htpasswd -c /etc/nginx/.htpasswd WEB

systemctl restart nginx
