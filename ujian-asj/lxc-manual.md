# LXC Debian 12 / 13 - Setup Manual

Panduan manual (copas per blok) kalau tidak memakai [`setup.sh`](lxc-auto/setup.sh). Hasilnya sama dengan script otomatis.

- Jalankan sebagai `root` di LXC Debian 12 atau 13 (IP `192.168.30.10/24`, gateway `192.168.30.1`).
- Domain: `lab-smk.wirasaba.net`, `www.lab-smk.wirasaba.net`, `monitor.lab-smk.wirasaba.net`.

## 1. Install Paket

Tanpa `apt upgrade` (rawan hang di nested virtualization).

```bash
apt update
apt install -y bind9 bind9utils apache2 openssl curl git snmp
```

## 2. Konfigurasi BIND9 (Forward + Reverse Zone)

Opsi (forwarder 8.8.8.8) dan daftar zone: forward `lab-smk.wirasaba.net` dan reverse `30.168.192.in-addr.arpa`.

```bash
cat > /etc/bind/named.conf.options <<'EOF'
options {
    directory "/var/cache/bind";
    forwarders { 8.8.8.8; };
    allow-query { any; };
    allow-recursion { any; };
    dnssec-validation auto;
    listen-on-v6 { any; };
};
EOF

cat > /etc/bind/named.conf.local <<'EOF'
zone "lab-smk.wirasaba.net" {
    type master;
    file "/etc/bind/db.lab-smk.wirasaba.net";
};

zone "30.168.192.in-addr.arpa" {
    type master;
    file "/etc/bind/db.30.168.192";
};
EOF
```

Forward zone (nama ke IP):

```bash
cat > /etc/bind/db.lab-smk.wirasaba.net <<'EOF'
$TTL 604800
@   IN  SOA lab-smk.wirasaba.net. admin.lab-smk.wirasaba.net. (
            1                 ; serial
            604800            ; refresh
            86400             ; retry
            2419200           ; expire
            604800 )          ; negative cache TTL
@       IN  NS  lab-smk.wirasaba.net.
@       IN  A   192.168.30.10
www     IN  A   192.168.30.10
monitor IN  A   192.168.30.10
EOF
```

Reverse zone (IP ke nama, supaya `nslookup 192.168.30.10` berhasil):

```bash
cat > /etc/bind/db.30.168.192 <<'EOF'
$TTL 604800
@   IN  SOA lab-smk.wirasaba.net. admin.lab-smk.wirasaba.net. (
            1                 ; serial
            604800            ; refresh
            86400             ; retry
            2419200           ; expire
            604800 )          ; negative cache TTL
@   IN  NS  lab-smk.wirasaba.net.
10  IN  PTR lab-smk.wirasaba.net.
10  IN  PTR www.lab-smk.wirasaba.net.
10  IN  PTR monitor.lab-smk.wirasaba.net.
EOF
```

Cek konfigurasi:

```bash
named-checkconf
named-checkzone lab-smk.wirasaba.net /etc/bind/db.lab-smk.wirasaba.net
named-checkzone 30.168.192.in-addr.arpa /etc/bind/db.30.168.192
```

## 3. Generate SSL Self-Signed (SAN)

Satu sertifikat untuk tiga nama.

```bash
mkdir -p /etc/ssl/wirasaba
openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout /etc/ssl/wirasaba/wirasaba.key -out /etc/ssl/wirasaba/wirasaba.crt \
  -subj "/C=ID/O=SMK Wirasaba/CN=lab-smk.wirasaba.net" \
  -addext "subjectAltName=DNS:lab-smk.wirasaba.net,DNS:www.lab-smk.wirasaba.net,DNS:monitor.lab-smk.wirasaba.net"
chmod 600 /etc/ssl/wirasaba/wirasaba.key
```

## 4. Konfigurasi Apache2 & Reverse Proxy Netdata

Aktifkan modul dan salin halaman web dari repo.

```bash
a2enmod ssl proxy proxy_http rewrite
rm -rf /opt/ujian-tkj
git clone https://github.com/FadilSukaKomputer/uprak-tkj-2027.git /opt/ujian-tkj
cp -r /opt/ujian-tkj/ujian-asj/lxc-auto/web/. /var/www/html/
echo "ServerName lab-smk.wirasaba.net" > /etc/apache2/conf-available/servername.conf
a2enconf servername
```

Buat VirtualHost: website (HTTP redirect ke HTTPS) dan monitor (reverse proxy ke Netdata).

```bash
cat > /etc/apache2/sites-available/lab-smk.conf <<'EOF'
# --- Website: lab-smk.wirasaba.net & www ---
<VirtualHost *:80>
    ServerName lab-smk.wirasaba.net
    ServerAlias www.lab-smk.wirasaba.net
    RewriteEngine On
    RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

<VirtualHost *:443>
    ServerName lab-smk.wirasaba.net
    ServerAlias www.lab-smk.wirasaba.net
    DocumentRoot /var/www/html
    SSLEngine on
    SSLCertificateFile    /etc/ssl/wirasaba/wirasaba.crt
    SSLCertificateKeyFile /etc/ssl/wirasaba/wirasaba.key
</VirtualHost>

# --- Monitoring: monitor.lab-smk.wirasaba.net (reverse proxy ke Netdata) ---
<VirtualHost *:80>
    ServerName monitor.lab-smk.wirasaba.net
    RewriteEngine On
    RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</VirtualHost>

<VirtualHost *:443>
    ServerName monitor.lab-smk.wirasaba.net
    SSLEngine on
    SSLCertificateFile    /etc/ssl/wirasaba/wirasaba.crt
    SSLCertificateKeyFile /etc/ssl/wirasaba/wirasaba.key
    ProxyPreserveHost On
    ProxyPass        / http://127.0.0.1:19999/
    ProxyPassReverse / http://127.0.0.1:19999/
</VirtualHost>
EOF

a2dissite 000-default
a2ensite lab-smk
apache2ctl configtest
```

## 5. Install Netdata & Config SNMP Router (192.168.30.1)

Netdata dipasang sebagai static build di `/opt/netdata`, tanpa bergantung pada repo `apt` (paket `netdata` tidak ada di Debian 13).

```bash
curl -fsSL https://get.netdata.cloud/kickstart.sh -o /tmp/kickstart.sh
sh /tmp/kickstart.sh --non-interactive --static-only --disable-telemetry
```

Config kolektor SNMP v2c ke MikroTik (SNMP di router harus aktif, lihat [mikrotik.md](mikrotik.md)). Lokasi config: `/opt/netdata/etc/netdata/go.d/snmp.conf`.

```bash
mkdir -p /opt/netdata/etc/netdata/go.d

cat > /opt/netdata/etc/netdata/go.d/snmp.conf <<'EOF'
jobs:
  - name: mikrotik
    hostname: 192.168.30.1
    community: public
    create_vnode: false
    options:
      version: 2
EOF
```

Catatan: kalau Netdata dipasang lewat `apt install -y netdata` (hanya Debian 12), lokasi config-nya `/etc/netdata/go.d/snmp.conf`.

## 6. Restart & Cek Status

```bash
systemctl restart named apache2 netdata
systemctl is-active named apache2 netdata
snmpget -v2c -c public 192.168.30.1 1.3.6.1.2.1.1.5.0
```

Ketiga layanan harus `active`, dan `snmpget` menampilkan nama router. Tes dari PC klien (tes terakhir adalah reverse lookup, hasilnya tiga nama domain):

```
nslookup lab-smk.wirasaba.net 192.168.30.10
nslookup www.lab-smk.wirasaba.net 192.168.30.10
nslookup monitor.lab-smk.wirasaba.net 192.168.30.10
nslookup 192.168.30.10 192.168.30.10
```

Lalu buka `https://lab-smk.wirasaba.net` dan `https://monitor.lab-smk.wirasaba.net` (peringatan sertifikat itu normal karena self-signed).
