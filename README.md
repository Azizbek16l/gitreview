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
sudo systemctl enable --now nftables suricata suricata-update.timer
```

## Tarkib

| Yo'l | Tavsif |
|------|--------|
| `install/install.sh` | Paketlarni o'rnatish, kernel sozlash, service enable |
| `firewall/nftables.conf` | nftables ruleset (WAN/LAN/DMZ/MGMT zonalari) |
| `suricata/suricata.yaml` | Suricata asosiy konfiguratsiyasi (NFQUEUE / IPS) |
| `suricata/rules/dlp.rules` | DLP qoidalari (PAN, PII, secrets) |
| `suricata/rules/local.rules` | Qo'shimcha IPS qoidalari |
| `netplan/01-ngfw.yaml` | Hyper-V / VMware uchun bridge + VLAN konfiguratsiyasi |
| `systemd/*.service` | IPS boot-order va NFQUEUE boshqaruvi |
| `scripts/` | Backup, policy reload, log analiz yordamchi skriptlari |
| `docs/DEPLOY.md` | To'liq o'rnatish va diagnostika qo'llanmasi |

## Tizim talablari

- Ubuntu Server 22.04 LTS yoki 24.04 LTS (minimal / core)
- 2+ vCPU, 4 GB RAM (kichik setlar uchun), prod uchun 8 GB+
- Kamida 2 ta NIC (WAN + LAN), yoki 1 NIC + VLAN trunk
- Hyper-V uchun: Integration Services yoqilgan, MAC spoofing **enabled**
- VMware uchun: vmxnet3 adapter, Promiscuous va Forged Transmits = Accept

Batafsil: [`docs/DEPLOY.md`](docs/DEPLOY.md)
