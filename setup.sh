#!/usr/bin/env bash
# Otomatisasi server Ujian Praktik TKJ - SMK Wirasaba
# Target: LXC Debian 12/13 (192.168.30.10/24, GW 192.168.30.1). Jalankan sebagai root.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

DOMAIN="lab-smk.wirasaba.net"
IP="192.168.30.10"
ROUTER="192.168.30.1"
SSL_DIR="/etc/ssl/wirasaba"
REPO_URL="https://github.com/FadilSukaKomputer/uprak-tkj-2027.git"

[ "$(id -u)" -eq 0 ] || { echo "Jalankan sebagai root!"; exit 1; }

echo "==> [1/6] Install paket"
apt-get update
apt-get install -y bind9 bind9utils apache2 openssl curl git snmp

# Cari folder web/ (kalau dijalankan via curl, clone repo dulu)
SRC="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
if [ ! -d "$SRC/web" ]; then
  rm -rf /opt/ujian-tkj
  git clone -q "$REPO_URL" /opt/ujian-tkj
  SRC="/opt/ujian-tkj/ujian-asj/lxc-auto"
fi

echo "==> [2/6] DNS Server (BIND9)"
IFS=. read -r O1 O2 O3 O4 <<< "$IP"   # pecah IP untuk reverse zone
REV="$O3.$O2.$O1.in-addr.arpa"

cat > /etc/bind/named.conf.options <<EOF
options {
    directory "/var/cache/bind";
    forwarders { 8.8.8.8; };
    allow-query { any; };
    allow-recursion { any; };
    dnssec-validation auto;
    listen-on-v6 { any; };
};
EOF

cat > /etc/bind/named.conf.local <<EOF
zone "$DOMAIN" {
    type master;
    file "/etc/bind/db.$DOMAIN";
};

zone "$REV" {
    type master;
    file "/etc/bind/db.$O3.$O2.$O1";
};
EOF

cat > "/etc/bind/db.$DOMAIN" <<EOF
\$TTL 604800
@   IN  SOA $DOMAIN. admin.$DOMAIN. (
            $(date +%Y%m%d)01 ; serial
            604800            ; refresh
            86400             ; retry
            2419200           ; expire
            604800 )          ; negative cache TTL
@       IN  NS  $DOMAIN.
@       IN  A   $IP
www     IN  A   $IP
monitor IN  A   $IP
EOF

cat > "/etc/bind/db.$O3.$O2.$O1" <<EOF
\$TTL 604800
@   IN  SOA $DOMAIN. admin.$DOMAIN. (
            $(date +%Y%m%d)01 ; serial
            604800            ; refresh
            86400             ; retry
            2419200           ; expire
            604800 )          ; negative cache TTL
@   IN  NS  $DOMAIN.
$O4  IN  PTR $DOMAIN.
$O4  IN  PTR www.$DOMAIN.
$O4  IN  PTR monitor.$DOMAIN.
EOF

named-checkconf
named-checkzone "$DOMAIN" "/etc/bind/db.$DOMAIN"
named-checkzone "$REV" "/etc/bind/db.$O3.$O2.$O1"

echo "==> [3/6] Sertifikat SSL self-signed (1 sertifikat, 3 SAN)"
mkdir -p "$SSL_DIR"
openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout "$SSL_DIR/wirasaba.key" -out "$SSL_DIR/wirasaba.crt" \
  -subj "/C=ID/O=SMK Wirasaba/CN=$DOMAIN" \
  -addext "subjectAltName=DNS:$DOMAIN,DNS:www.$DOMAIN,DNS:monitor.$DOMAIN"
chmod 600 "$SSL_DIR/wirasaba.key"

echo "==> [4/6] Web Server (Apache2)"
a2enmod -q ssl proxy proxy_http rewrite
cp -r "$SRC/web/." /var/www/html/
echo "ServerName $DOMAIN" > /etc/apache2/conf-available/servername.conf
a2enconf -q servername

cat > /etc/apache2/sites-available/lab-smk.conf <<EOF
# --- Website: lab-smk.wirasaba.net & www ---
<VirtualHost *:80>
    ServerName $DOMAIN
    ServerAlias www.$DOMAIN
    RewriteEngine On
    RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

<VirtualHost *:443>
    ServerName $DOMAIN
    ServerAlias www.$DOMAIN
    DocumentRoot /var/www/html
    SSLEngine on
    SSLCertificateFile    $SSL_DIR/wirasaba.crt
    SSLCertificateKeyFile $SSL_DIR/wirasaba.key
</VirtualHost>

# --- Monitoring: monitor.lab-smk.wirasaba.net (reverse proxy ke Netdata) ---
<VirtualHost *:80>
    ServerName monitor.$DOMAIN
    RewriteEngine On
    RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

<VirtualHost *:443>
    ServerName monitor.$DOMAIN
    SSLEngine on
    SSLCertificateFile    $SSL_DIR/wirasaba.crt
    SSLCertificateKeyFile $SSL_DIR/wirasaba.key
    ProxyPreserveHost On
    ProxyPass        / http://127.0.0.1:19999/
    ProxyPassReverse / http://127.0.0.1:19999/
</VirtualHost>
EOF

a2dissite -q 000-default
a2ensite -q lab-smk
apache2ctl configtest

echo "==> [5/6] Monitoring (Netdata + SNMP router)"
if curl -fsSL --max-time 60 https://get.netdata.cloud/kickstart.sh -o /tmp/kickstart.sh \
   && timeout 900 sh /tmp/kickstart.sh --non-interactive --static-only --disable-telemetry; then
  echo "Netdata terpasang via kickstart (static)"
else
  echo "Kickstart gagal -> coba fallback ke apt (khusus Debian 12)"
  apt-get install -y netdata
fi

# Folder config: static build di /opt/netdata, kalau pakai apt (Debian 12) di /etc/netdata
CONF=/etc/netdata
[ -d /opt/netdata/etc/netdata ] && CONF=/opt/netdata/etc/netdata
mkdir -p "$CONF/go.d"

# SNMP v2c ke MikroTik; profil bawaan Netdata otomatis mengenali CPU, memory, interface
cat > "$CONF/go.d/snmp.conf" <<EOF
jobs:
  - name: mikrotik
    hostname: $ROUTER
    community: public
    create_vnode: false
    options:
      version: 2
EOF

echo "==> [6/6] Restart layanan"
systemctl restart named apache2 netdata

echo
echo "=========== RINGKASAN ==========="
for s in named apache2 netdata; do
  if systemctl is-active --quiet "$s"; then echo "[ OK ]  $s"; else echo "[FAIL]  $s"; fi
done
if snmpget -v2c -c public -t 2 -r 1 "$ROUTER" 1.3.6.1.2.1.1.5.0 >/dev/null 2>&1; then
  echo "[ OK ]  SNMP router $ROUTER"
else
  echo "[FAIL]  SNMP router $ROUTER (aktifkan SNMP di MikroTik)"
fi
echo
echo "Website : https://$DOMAIN"
echo "Monitor : https://monitor.$DOMAIN"
