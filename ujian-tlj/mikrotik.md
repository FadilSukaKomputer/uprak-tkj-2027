# MikroTik - Ujian TLJ

RouterOS v6 (v6.47 / v6.49). Salin tiap blok ke **New Terminal**. Untuk MikroTik B pilih salah satu versi: Bridge atau Switch Chip.

## 1. MikroTik A (Wifi Router RB941)

```rsc
# 1. VLAN (di ether2)
/interface vlan
add name=vlan20-labkom vlan-id=20 interface=ether2
add name=vlan30-labasper vlan-id=30 interface=ether2
add name=vlan40-bengkel vlan-id=40 interface=ether2

# 2. DHCP Client (Internet) & DNS
/ip dhcp-client
add interface=ether1 disabled=no
/ip dns
set servers=8.8.8.8 allow-remote-requests=yes

# 3. IP Address (VLAN & WLAN)
/ip address
add address=192.168.40.1/24 interface=vlan20-labkom
add address=192.168.60.1/24 interface=vlan30-labasper
add address=192.168.80.1/24 interface=vlan40-bengkel
add address=192.168.20.1/24 interface=wlan1

# 4. Firewall NAT (Internet + Redirect Web Proxy khusus Hotspot)
/ip firewall nat
add chain=srcnat out-interface=ether1 action=masquerade
add chain=dstnat protocol=tcp dst-port=80 src-address=192.168.20.0/24 action=redirect to-ports=8080

# 5. DHCP Server (3 VLAN + WLAN)
/ip pool
add name=pool-vlan20 ranges=192.168.40.10-192.168.40.50
add name=pool-vlan30 ranges=192.168.60.10-192.168.60.50
add name=pool-vlan40 ranges=192.168.80.10-192.168.80.100
add name=pool-wlan ranges=192.168.20.10-192.168.20.50

/ip dhcp-server network
add address=192.168.40.0/24 gateway=192.168.40.1 dns-server=8.8.8.8
add address=192.168.60.0/24 gateway=192.168.60.1 dns-server=8.8.8.8
add address=192.168.80.0/24 gateway=192.168.80.1 dns-server=8.8.8.8
add address=192.168.20.0/24 gateway=192.168.20.1 dns-server=8.8.8.8

/ip dhcp-server
add name=dhcp-vlan20 interface=vlan20-labkom address-pool=pool-vlan20 disabled=no
add name=dhcp-vlan30 interface=vlan30-labasper address-pool=pool-vlan30 disabled=no
add name=dhcp-vlan40 interface=vlan40-bengkel address-pool=pool-vlan40 disabled=no
add name=dhcp-wlan interface=wlan1 address-pool=pool-wlan disabled=no

# 6. Konfigurasi Wireless (WLAN)
/interface wireless security-profiles
add name=pass-wifi mode=dynamic-keys authentication-types=wpa2-psk wpa2-pre-shared-key=12345678
/interface wireless
set wlan1 mode=ap-bridge band=2ghz-b/g/n ssid="siswa_NoAbsen" security-profile=pass-wifi disabled=no

# 7. Hotspot & 5 User + Limit Bandwidth
/ip hotspot profile
add name=hsprof-smk hotspot-address=192.168.20.1 dns-name=portalsmk.sch.id html-directory=hotspot use-cookie=no http-chap=yes http-cookie-lifetime=3d https=yes http-pap=yes
/ip hotspot
add name=hotspot-smk interface=wlan1 address-pool=pool-wlan profile=hsprof-smk disabled=no

/ip hotspot user profile
add name=prof-kepsek rate-limit=5M/5M
add name=prof-guru rate-limit=4M/4M
add name=prof-siswa rate-limit=1M/1M
add name=prof-satpam rate-limit=512k/512k
add name=prof-kaprodi rate-limit=10M/10M

/ip hotspot user
add name=Kepsek password=123 profile=prof-kepsek
add name=Guru password=234 profile=prof-guru
add name=Siswa password=345 profile=prof-siswa
add name=Satpam password=567 profile=prof-satpam
add name="Kepala Prodi tkj" password=789 profile=prof-kaprodi

# 8. Blocking HTTPS (Layer 7 - minimal 2 web, khusus Hotspot)
/ip firewall layer7-protocol
add name=blok-https regexp="^.+(wikipedia.org|detik.com).*\$"
/ip firewall filter
add chain=forward src-address=192.168.20.0/24 layer7-protocol=blok-https action=drop

# 9. Blocking HTTP (Web Proxy - httpforever.com)
/ip proxy
set enabled=yes port=8080 cache-administrator=admin@portalsmk.sch.id
/ip proxy access
add dst-host=*httpforever.com* action=deny
```

## 2. MikroTik B (Switch - Versi Menu Bridge)

```rsc
# 1. Buat Bridge
/interface bridge
add name=bridge1

# 2. Masukkan Port & PVID (Access Port)
/interface bridge port
add bridge=bridge1 interface=ether1
add bridge=bridge1 interface=ether2 pvid=20
add bridge=bridge1 interface=ether3 pvid=30
add bridge=bridge1 interface=ether4 pvid=40

# 3. Daftarkan Trunk (tagged) & Access (untagged)
/interface bridge vlan
add bridge=bridge1 tagged=ether1 untagged=ether2 vlan-ids=20
add bridge=bridge1 tagged=ether1 untagged=ether3 vlan-ids=30
add bridge=bridge1 tagged=ether1 untagged=ether4 vlan-ids=40

# 4. Aktifkan VLAN Filtering (Wajib paling akhir)
/interface bridge
set bridge1 vlan-filtering=yes
```

## 3. MikroTik B (Switch - Versi Menu Switch Chip)

```rsc
# 1. Buat Bridge dan masukkan port 1-4
/interface bridge
add name=bridge1
/interface bridge port
add bridge=bridge1 interface=ether1
add bridge=bridge1 interface=ether2
add bridge=bridge1 interface=ether3
add bridge=bridge1 interface=ether4

# 2. Daftarkan VLAN di Switch Chip
/interface ethernet switch vlan
add switch=switch1 vlan-id=20 ports=ether1,ether2
add switch=switch1 vlan-id=30 ports=ether1,ether3
add switch=switch1 vlan-id=40 ports=ether1,ether4

# 3. Atur Mode Secure & Always-Strip (Jalankan paling akhir)
/interface ethernet switch port
set ether1 vlan-mode=secure vlan-header=add-if-missing
set ether2 vlan-mode=secure vlan-header=always-strip default-vlan-id=20
set ether3 vlan-mode=secure vlan-header=always-strip default-vlan-id=30
set ether4 vlan-mode=secure vlan-header=always-strip default-vlan-id=40
```
