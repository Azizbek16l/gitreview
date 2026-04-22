# NGFW — Deployment Guide

Ushbu qo'llanma Ubuntu Server 22.04 / 24.04 (core) tizimida NGFW'ni
Hyper-V yoki VMware virtual mashinasida sozlash qadamlarini yoritadi.

## 1. VM tayyorlash

### Hyper-V

| Parametr | Qiymat |
|----------|--------|
| Generation | 2 (UEFI) |
| vCPU | 2 (min), 4+ (prod) |
| RAM | 4 GB (min), 8 GB (prod) |
| Disk | 40 GB thin |
| Network Adapter 1 | External vSwitch (WAN) |
| Network Adapter 2 | Internal/Private vSwitch (LAN trunk) |
| MAC Spoofing | **Enabled** (Set-VMNetworkAdapter) |
| Secure Boot | Disabled (ba'zi kernel modullari uchun) |

PowerShell:
```powershell
New-VM -Name NGFW -Generation 2 -MemoryStartupBytes 8GB -NewVHDPath "C:\VHD\ngfw.vhdx" -NewVHDSizeBytes 42GB
Set-VMProcessor NGFW -Count 4
Get-VM NGFW | Get-VMNetworkAdapter | Set-VMNetworkAdapter -MacAddressSpoofing On
Set-VMNetworkAdapterVlan -VMName NGFW -VMNetworkAdapterName "LAN" -Trunk -AllowedVlanIdList "10,20,30,99" -NativeVlanId 0
```

### VMware ESXi / vSphere

| Parametr | Qiymat |
|----------|--------|
| Hardware version | 19+ |
| vCPU | 2 (min), 4+ (prod) |
| RAM | 4 GB (min), 8 GB (prod) |
| Disk | 40 GB thin |
| NIC type | **vmxnet3** (e1000 EMAS!) |
| NIC 1 | VM Network (WAN) |
| NIC 2 | Trunk Port Group, VLAN 4095 (VGT) |

Port Group Security (har ikkalasi uchun):
- Promiscuous mode = **Accept**
- MAC address changes = **Accept**
- Forged transmits = **Accept**

## 2. Ubuntu Server minimal o'rnatish

1. Ubuntu Server 22.04/24.04 ISO'dan yuklang.
2. Minimal install (no GUI, no snap store).
3. OpenSSH server'ni yoqing.
4. Foydalanuvchi: `ngfw` (sudo huquqi bilan).

## 3. NGFW o'rnatish

```bash
git clone <repo-url> /opt/ngfw
cd /opt/ngfw
sudo ./install/install.sh
```

Installer bajargandan so'ng:

```bash
# 1. Interfeys nomlarini tekshiring va zones.nft'ni moslashtiring
ip -br link show
sudo nano /etc/nftables.d/zones.nft

# 2. Netplan ko'chiring (Hyper-V yoki VMware versiyasini)
sudo cp netplan/01-ngfw-hyperv.yaml /etc/netplan/01-ngfw.yaml
sudo chmod 0600 /etc/netplan/01-ngfw.yaml
sudo netplan apply

# 3. Firewall va IPS'ni ishga tushiring
sudo systemctl start ngfw-firewall ngfw-ips
sudo ngfw-status
```

## 4. Sanity test

| Test | Buyruq | Kutilgan natija |
|------|--------|-----------------|
| nftables yuklangan | `nft list ruleset \| head` | `table inet ngfw` ko'rinadi |
| Forwarding yoqilgan | `sysctl net.ipv4.ip_forward` | `= 1` |
| Suricata ishlamoqda | `systemctl is-active ngfw-ips` | `active` |
| NFQUEUE ulangan | `nft list ruleset \| grep queue` | `queue num 0-3 ...` |
| EVE log yoziladi | `tail /var/log/suricata/eve.json` | JSON eventlar |
| DLP test (EICAR) | `curl localhost -d "X5O!P%@AP[4\PZX54(P^)7CC)7}\$EICAR..."` | DROP + alert |
| IPS test (SQLi) | `curl 'http://example.com/?q=union+select'` | alert (agar prod test qilsangiz) |

Suricata'ni tezda tekshirish uchun:
```bash
curl http://testmynids.org/uid/index.html
# -> GPL ATTACK_RESPONSE id check returned root (sid:2100498) alert kelishi kerak
```

## 5. Kundalik operatsiyalar

```bash
# Status
ngfw-status

# Top alert'lar
ngfw-top-alerts 20

# IP bloklash / ochish
sudo ngfw-block-ip 203.0.113.42 24h
sudo ngfw-unblock-ip 203.0.113.42

# Konfig o'zgartirish + xavfsiz reload
sudo nano /etc/nftables.d/zones.nft
sudo ngfw-reload

# Backup
sudo ngfw-backup /mnt/nas/ngfw-backups
```

## 6. Loglar

| Fayl | Tavsif |
|------|--------|
| `/var/log/suricata/eve.json` | Asosiy JSON events (alert, http, dns, tls) |
| `/var/log/suricata/fast.log` | Oddiy matn alert'lar |
| `/var/log/suricata/stats.log` | Performance metrikalari (har 10s) |
| `/var/log/suricata/clamav.log` | ClamAV infeksiyalar (modul yoqilgan bo'lsa) |
| `journalctl -u ngfw-ips` | Suricata daemon logi |
| `journalctl -u ngfw-firewall` | nftables yuklash logi |

### Log yuborish (SIEM)

EVE JSON formatini `filebeat` / `fluent-bit` / `rsyslog imfile` orqali
Elasticsearch / Graylog / Wazuh / Splunk'ga uzatish mumkin.

Filebeat misoli:
```yaml
filebeat.inputs:
  - type: filestream
    paths: [/var/log/suricata/eve.json]
    parsers: [ndjson: { keys_under_root: true }]
output.elasticsearch:
  hosts: ["siem.corp.local:9200"]
```

## 7. Performance tuning

Trafik 1 Gbps'dan yuqori bo'lsa:

1. **vCPU** ko'paytiring (har 1 Gbps uchun ~1 core).
2. `threading.worker-cpu-set` = barcha CPU'lar.
3. `af-packet ring-size` = 524288.
4. `detect.profile` = `high`.
5. `stream.memcap` = 2 GB, `flow.memcap` = 1 GB.
6. Hyper-V'da **VMQ** va **RSS** yoqing.
7. VMware'da **vmxnet3 multi-queue** (`ethtool -L ens192 combined 4`).

## 8. Troubleshooting

### Firewall yuklanmadi
```bash
sudo nft -c -f /etc/nftables.conf    # sintaksis xatosi
journalctl -u ngfw-firewall -n 50
```

### Suricata IPS ishlamayapti
```bash
# NFQUEUE modulini tekshiring
lsmod | grep nfnetlink_queue
modprobe nfnetlink_queue
# Queue uchun ruxsatni
sudo setcap cap_net_admin,cap_net_raw+eip /usr/bin/suricata
```

### Trafik butunlay to'xtadi
```bash
# Avariya uchun — flush va o'chirish
sudo nft flush ruleset
sudo systemctl stop ngfw-ips
# Qayta yoqish va sozlash
```

### IPS juda ko'p false-positive
```bash
# Noto'g'ri qoidani vaqtinchalik o'chirish:
echo "disable-sid: 2012345" >> /etc/suricata/disable.conf
sudo suricata-update
sudo systemctl reload ngfw-ips
```

### NIC offload muammolari (paket buzilishi)
```bash
sudo ngfw-nic-tune              # qaytadan disable qiladi
ethtool -k eth0 | grep -E 'gro|tso|lro'   # OFF bo'lishi kerak
```
