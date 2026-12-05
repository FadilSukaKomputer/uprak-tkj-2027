# Uprak TKJ 2027

Kumpulan konfigurasi dan script Ujian Praktik TKJ SMK Wirasaba.

## Daftar Isi

**Ujian ASJ**
- [MikroTik: Router A + Switch B](ujian-asj/mikrotik.md)
- [Setup LXC manual](ujian-asj/lxc-manual.md)
- [Setup LXC otomatis (`setup.sh`)](ujian-asj/lxc-auto/setup.sh)

**Ujian TLJ**
- [MikroTik: Wifi Router RB941 + Switch B](ujian-tlj/mikrotik.md)

## Struktur

```
├── README.md
├── ujian-asj/
│   ├── mikrotik.md
│   ├── lxc-manual.md
│   └── lxc-auto/
│       ├── setup.sh
│       └── web/
│           └── index.html
└── ujian-tlj/
    └── mikrotik.md
```

## Auto-Deploy LXC (Ujian ASJ)

Prasyarat:

- LXC **Debian 12 (Bookworm) atau Debian 13 (Trixie)** di Proxmox, termasuk nested virtualization, dengan **Nesting aktif** (Options > Features > Nesting)
- IP static `192.168.30.10/24`, gateway `192.168.30.1` (MikroTik), dan akses internet
- Login sebagai `root` (tanpa `sudo`)
- MikroTik A sudah dikonfigurasi (termasuk `/snmp set enabled=yes`), lihat [mikrotik.md](ujian-asj/mikrotik.md). Klien VLAN 10 dan 20 otomatis memakai DNS `192.168.30.10` dari DHCP.

Satu baris, siap copas:

```bash
bash -c "$(wget -qO- https://raw.githubusercontent.com/FadilSukaKomputer/uprak-tkj-2027/main/ujian-asj/lxc-auto/setup.sh)"
```
```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/FadilSukaKomputer/uprak-tkj-2027/main/ujian-asj/lxc-auto/setup.sh)"
```

Catatan:

- Jika `curl` belum ada: `apt update && apt install -y curl`.
- Script otomatis `git clone` repo ini ke `/opt/ujian-tkj` untuk mengambil folder `web/`. Isi Biodata di `ujian-asj/lxc-auto/web/index.html` dan push ke GitHub **sebelum** menjalankan perintah di atas.
- Tanpa GitHub (folder repo sudah ada di LXC): `cd ujian-asj/lxc-auto && bash setup.sh`
- Tanpa script: ikuti [lxc-manual.md](ujian-asj/lxc-manual.md).
- Netdata dipasang sebagai static build di `/opt/netdata`, tanpa bergantung pada repo `apt` (paket `netdata` tidak ada di Debian 13). Fallback `apt` hanya berlaku untuk Debian 12.

## Checklist Pengujian

- [ ] Ringkasan di akhir script: semua baris `[ OK ]`
- [ ] DNS, dari klien:
  ```
  nslookup lab-smk.wirasaba.net 192.168.30.10
  nslookup www.lab-smk.wirasaba.net 192.168.30.10
  nslookup monitor.lab-smk.wirasaba.net 192.168.30.10
  ```
  Ketiganya harus menjawab `192.168.30.10`.
- [ ] Buka `https://lab-smk.wirasaba.net`: halaman TKJ tampil (4 bagian). Peringatan sertifikat itu normal karena self-signed.
- [ ] Buka `http://lab-smk.wirasaba.net`: otomatis pindah ke HTTPS. Cek juga `https://www.lab-smk.wirasaba.net`.
- [ ] Buka `https://monitor.lab-smk.wirasaba.net`: dashboard Netdata tampil.
- [ ] Di dashboard Netdata, cari `snmp`: grafik CPU dan Memory router MikroTik muncul.
- [ ] Cek SAN sertifikat:
  ```
  openssl x509 -in /etc/ssl/wirasaba/wirasaba.crt -noout -ext subjectAltName
  ```

## Jika Ada yang Gagal

| Gejala | Cek |
|---|---|
| Layanan `[FAIL]` | `systemctl status named apache2 netdata` dan `journalctl -u <layanan> -n 30` |
| DNS tidak menjawab | `named-checkconf` dan `named-checkzone lab-smk.wirasaba.net /etc/bind/db.lab-smk.wirasaba.net` |
| Apache error | `apache2ctl configtest` |
| SNMP router `[FAIL]` | Pastikan SNMP aktif di MikroTik, lalu tes: `snmpget -v2c -c public 192.168.30.1 1.3.6.1.2.1.1.5.0` |
| Grafik router tidak muncul | Gunakan Netdata versi terbaru (hasil kickstart). Versi dari `apt` bisa lebih lama dan belum mengenali router otomatis. |
