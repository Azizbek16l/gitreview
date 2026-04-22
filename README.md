# NGFW — Next-Generation Firewall (Ubuntu Server)

Hyper-V va VMware virtualizatsiya muhitlari uchun mo'ljallangan, Ubuntu Server
core'da ishlaydigan Next-Generation Firewall yechimi. IPS (Suricata IPS
rejimida, `NFQUEUE` orqali) va DLP (sensitive ma'lumot chiqib ketishini
aniqlash) himoyasi bilan jihozlangan.

## Xususiyatlar

- **Stateful L3/L4 firewall** — nftables asosida (zone-based policy).
- **Application-layer filtering** — Suricata `app-layer` protocol detection
  (HTTP, TLS/SNI, DNS, SSH, SMB, FTP).
- **IPS (Intrusion Prevention)** — Suricata inline NFQUEUE rejimida, ET Open
  qoidalari va custom qoidalar.
- **DLP** — kredit karta raqamlari (PAN + Luhn), pasport/INN, AWS/GCP/Azure
  kalitlari, JWT, PEM private key va maxfiy fayllarning chiqib ketishini
  bloklaydi.
- **Virtualizatsiya** — Hyper-V (`hv_netvsc`) va VMware (`vmxnet3`) virtual
  NIC'lari bilan ishlashga moslashtirilgan. SR-IOV, promisc rejim, bridged
  va trunk (VLAN) ulanishlarni qo'llab-quvvatlaydi.
- **Observability** — EVE JSON loglar, systemd-journal, fail2ban integratsiyasi.
- **Headless / server core** — faqat CLI, GUI talab qilmaydi.

## Tezkor o'rnatish

```bash
sudo ./install/install.sh
sudo cp netplan/01-ngfw-hyperv.yaml /etc/netplan/01-ngfw.yaml   # yoki vmware
sudo chmod 0600 /etc/netplan/01-ngfw.yaml && sudo netplan apply
sudo systemctl start ngfw-firewall ngfw-ips
sudo ngfw-status
```

## Tarkib

| Yo'l | Tavsif |
|------|--------|
| `install/install.sh` | Paketlarni o'rnatish, kernel sozlash, service enable |
| `install/sysctl-ngfw.conf` | Forwarding, anti-spoof, conntrack tuning |
| `install/nic-tune.sh` | hv_netvsc / vmxnet3 offload disable (IPS inline) |
| `firewall/nftables.conf` | nftables asosiy ruleset (zone-based) |
| `firewall/zones.nft` | Interfeys -> zona xaritasi (site-specific) |
| `firewall/policies.nft` | DMZ host/port ro'yxatlari |
| `firewall/geoip-update.sh` | GeoIP set yangilash (ipdeny.com) |
| `suricata/suricata.yaml` | Suricata konfiguratsiyasi (NFQUEUE IPS) |
| `suricata/rules/dlp.rules` | DLP qoidalari (PAN, PII, secrets, private keys) |
| `suricata/rules/local.rules` | L7 app filter, malware C2, web attacks |
| `modules/clamav/` | Anti-malware fayl skaneri (ixtiyoriy) |
| `modules/tls-bump/` | Squid TLS interception (ixtiyoriy) |
| `modules/identity/` | RADIUS accounting + AD integratsiyasi (ixtiyoriy) |
| `netplan/01-ngfw-hyperv.yaml` | Hyper-V uchun tarmoq konfiguratsiyasi |
| `netplan/01-ngfw-vmware.yaml` | VMware uchun tarmoq konfiguratsiyasi |
| `systemd/*.service` | NGFW servis unitlari (firewall, IPS, update, NIC tune) |
| `scripts/ngfw-*` | Status, reload, block/unblock, backup, top-alerts |
| `docs/DEPLOY.md` | O'rnatish va diagnostika qo'llanmasi |
| `docs/ARCHITECTURE.md` | Topologiya va data-plane oqimi |
| `docs/THREAT-MODEL.md` | Himoya qatlamlari va cheklashlar |

## Tizim talablari

- Ubuntu Server 22.04 LTS yoki 24.04 LTS (minimal / core)
- 2+ vCPU, 4 GB RAM (kichik setlar uchun), prod uchun 8 GB+
- Kamida 2 ta NIC (WAN + LAN), yoki 1 NIC + VLAN trunk
- Hyper-V uchun: Integration Services yoqilgan, MAC spoofing **enabled**
- VMware uchun: vmxnet3 adapter, Promiscuous va Forged Transmits = Accept

Batafsil: [`docs/DEPLOY.md`](docs/DEPLOY.md)
