# MikroTik - Ujian ASJ

RouterOS v6 (v6.47 / v6.49). Salin tiap blok ke **New Terminal**. Untuk MikroTik B pilih salah satu versi: Bridge atau Switch Chip.

## 1. MikroTik A (Router)

```rsc
# 1. VLAN
/interface vlan
add name=vlan10 vlan-id=10 interface=ether2
add name=vlan20 vlan-id=20 interface=ether2
add name=vlan30 vlan-id=30 interface=ether2

# 2. DHCP Client (Internet)
/ip dhcp-client
add interface=ether1 disabled=no

# 3. IP Address
/ip address
add address=192.168.10.1/24 interface=vlan10
add address=192.168.20.1/24 interface=vlan20
add address=192.168.30.1/24 interface=vlan30

# 4. DNS
/ip dns
set servers=8.8.8.8 allow-remote-requests=yes

# 5. Firewall NAT
/ip firewall nat
add chain=srcnat out-interface=ether1 action=masquerade

# 6. DHCP Server (VLAN 10 & 20)
/ip pool
add name=pool-vlan10 ranges=192.168.10.2-192.168.10.254
add name=pool-vlan20 ranges=192.168.20.2-192.168.20.254

/ip dhcp-server network
add address=192.168.10.0/24 gateway=192.168.10.1 dns-server=192.168.30.10,8.8.8.8
add address=192.168.20.0/24 gateway=192.168.20.1 dns-server=192.168.30.10,8.8.8.8

/ip dhcp-server
add name=dhcp-vlan10 interface=vlan10 address-pool=pool-vlan10 disabled=no
add name=dhcp-vlan20 interface=vlan20 address-pool=pool-vlan20 disabled=no

# 7. Amankan SSH & Winbox (Hanya VLAN 10 & 30)
/ip service
set ssh address=192.168.10.0/24,192.168.30.0/24
set winbox address=192.168.10.0/24,192.168.30.0/24

# 8. Firewall Filter Rule (Anti Brute-Force, Logging, Isolasi VLAN)
/ip firewall filter
add chain=input protocol=tcp dst-port=22,8291 src-address-list=blacklist action=drop log=yes log-prefix="BRUTEFORCE"
add chain=input protocol=tcp dst-port=22,8291 connection-state=new src-address-list=stage2 action=add-src-to-address-list address-list=blacklist address-list-timeout=1d
add chain=input protocol=tcp dst-port=22,8291 connection-state=new src-address-list=stage1 action=add-src-to-address-list address-list=stage2 address-list-timeout=1m
add chain=input protocol=tcp dst-port=22,8291 connection-state=new action=add-src-to-address-list address-list=stage1 address-list-timeout=1m

add chain=input protocol=tcp dst-port=22,8291 src-address=192.168.20.0/24 action=drop log=yes log-prefix="BLOKIR-SISWA"

add chain=forward src-address=192.168.10.0/24 dst-address=192.168.20.0/24 action=drop
add chain=forward src-address=192.168.20.0/24 dst-address=192.168.10.0/24 action=drop

# 9. SNMP (Untuk Monitoring Netdata)
/snmp
set enabled=yes
```

## 2. MikroTik B (Switch - Versi Menu Bridge)

```rsc
# 1. Buat Bridge
/interface bridge
add name=bridge1

# 2. Masukkan Port & PVID (Access Port)
/interface bridge port
add bridge=bridge1 interface=ether1
add bridge=bridge1 interface=ether2 pvid=10
add bridge=bridge1 interface=ether3 pvid=20
add bridge=bridge1 interface=ether4 pvid=30

# 3. Daftarkan Trunk (tagged) & Access (untagged)
/interface bridge vlan
add bridge=bridge1 tagged=ether1 untagged=ether2 vlan-ids=10
add bridge=bridge1 tagged=ether1 untagged=ether3 vlan-ids=20
add bridge=bridge1 tagged=ether1 untagged=ether4 vlan-ids=30

# 4. Aktifkan VLAN Filtering (Wajib paling akhir)
/interface bridge
set bridge1 vlan-filtering=yes
```

## 3. MikroTik B (Switch - Versi Menu Switch Chip)

```rsc
# 1. Buat Bridge & masukkan port 1-4
/interface bridge
add name=bridge1

/interface bridge port
add bridge=bridge1 interface=ether1
add bridge=bridge1 interface=ether2
add bridge=bridge1 interface=ether3
add bridge=bridge1 interface=ether4

# 2. Daftarkan VLAN di Switch Chip
/interface ethernet switch vlan
add switch=switch1 vlan-id=10 ports=ether1,ether2
add switch=switch1 vlan-id=20 ports=ether1,ether3
add switch=switch1 vlan-id=30 ports=ether1,ether4

# 3. Atur Mode Secure & Always-Strip (Wajib paling akhir)
/interface ethernet switch port
set ether1 vlan-mode=secure vlan-header=add-if-missing
set ether2 vlan-mode=secure vlan-header=always-strip default-vlan-id=10
set ether3 vlan-mode=secure vlan-header=always-strip default-vlan-id=20
set ether4 vlan-mode=secure vlan-header=always-strip default-vlan-id=30
```
