# NGFW Architecture

## Umumiy topologiya

```
                 ╔════════════╗
   Internet ─────╢   Router   ╟───────┐  eth0 / ens160 (WAN)
                 ╚════════════╝       │
                                      ▼
   ┌──────────────────────────────────────────────────────────┐
   │   Ubuntu Server VM (Hyper-V / VMware)  —  NGFW           │
   │                                                          │
   │  ┌─────────────────────────────────────────────────┐    │
   │  │ nftables  (table inet ngfw)                     │    │
   │  │   input / forward / output / nat chains         │    │
   │  │   zones: WAN  LAN  DMZ  MGMT  GUEST             │    │
   │  │   sets:  blacklist, bogons, scanners, geoip     │    │
   │  │   maps:  user_group  (identity-aware)           │    │
   │  └────────────────┬────────────────────────────────┘    │
   │                   │ queue num 0-3 (NFQUEUE)             │
   │                   ▼                                      │
   │  ┌─────────────────────────────────────────────────┐    │
   │  │ Suricata IPS  (inline NFQUEUE mode)             │    │
   │  │   app-layer: HTTP, TLS, DNS, SMB, SMTP, ...     │    │
   │  │   rules: ET Open + local.rules + dlp.rules      │    │
   │  │   file-extraction → /var/lib/suricata/files     │    │
   │  │   output: eve.json (→ SIEM)                     │    │
   │  └────────────────┬────────────────────────────────┘    │
   │                   │ fanout bypass                       │
   │                   ▼                                      │
   │  ┌─────────────────────────────────────────────────┐    │
   │  │ ClamAV scanner  (modul)                         │    │
   │  │   yangi fayllarni inotify bilan kuzatadi        │    │
   │  │   malware topilsa → src_ip blacklist'ga         │    │
   │  └─────────────────────────────────────────────────┘    │
   │                                                          │
   │  ┌──────────┐   ┌──────────┐   ┌──────────┐            │
   │  │ Squid    │   │ RADIUS   │   │ fail2ban │            │
   │  │ TLS bump │   │ id-agent │   │          │            │
   │  │ (modul)  │   │ (modul)  │   │          │            │
   │  └──────────┘   └──────────┘   └──────────┘            │
   └──────────────────────────────────────────────────────────┘
                       │  eth1 / ens192 (LAN trunk — VLAN tagged)
                       │
         ┌─────────────┼──────────────┬──────────────┐
         │             │              │              │
     VLAN 10       VLAN 20        VLAN 30        VLAN 99
     LAN           DMZ            Guest          MGMT
  10.10.10.0/24  10.10.20.0/24  10.10.30.0/24  10.10.99.0/24
```

## Data-plane oqimi (LAN → Internet)

1. LAN mijozdan paket `eth1.10 → br-lan` interfeysiga keladi.
2. nftables `forward` chainiga kiradi, `ct state` va `blacklist` tekshiruvi.
3. `lan_out` chainida: `oifname wan_ifaces queue num 0-3`.
4. Paket **Suricata NFQUEUE**ga uzatiladi — L7 inspect.
5. Suricata paketni `accept` / `drop` qiladi. `accept` bo'lsa, paket
   `lan_egress` chainiga qaytadi (port filter, GeoIP, app filter).
6. `postrouting` chainida masquerade (SNAT) qilinadi.
7. `eth0` (WAN) orqali chiqadi.

## Qaytish yo'nalishi (Internet → LAN)

1. WAN paketi `eth0` ga keladi.
2. nftables `prerouting` → DNAT qoidalari (DMZ uchun).
3. `forward` → `wan_in` chain: bogon filter, scanner detect.
4. DMZ uchun `queue num 0-3` → Suricata (external hujumlarni tekshiradi).
5. Suricata `accept` → paket DMZ hostga boradi.

## Control-plane oqimi (boshqaruv)

- SSH faqat `mgmt_ifaces` (10.10.99.0/24) tarafidan, rate-limited.
- Prometheus node_exporter — port 9100 (mgmt'dan).
- API (future) — 8443 TLS + JWT auth.

## Fayllarning joylashuvi

```
/etc/nftables.conf              → firewall/nftables.conf
/etc/nftables.d/zones.nft       → firewall/zones.nft (site-specific)
/etc/nftables.d/policies.nft    → firewall/policies.nft
/etc/suricata/suricata.yaml     → suricata/suricata.yaml
/etc/suricata/rules/dlp.rules   → suricata/rules/dlp.rules
/etc/suricata/rules/local.rules → suricata/rules/local.rules
/var/lib/suricata/rules/        → suricata-update tomonidan yaratiladi
/etc/ngfw/id-agent.yaml         → modules/identity/id-agent.yaml
/etc/squid/squid.conf           → modules/tls-bump/squid.conf (ixtiyoriy)
/etc/systemd/system/ngfw-*.*    → systemd/*
/usr/local/sbin/ngfw-*          → scripts/*
/var/log/suricata/*             → runtime logs
/var/backups/ngfw/*             → ngfw-backup natijasi
```

## High availability (HA) eslatmalari

HA talab qilinsa:

- Ikki VM `keepalived` bilan VRRP ishlatib WAN/LAN IP'ni ko'chiradi.
- State synchronization: `conntrackd` `/etc/conntrackd/conntrackd.conf`.
- Konfigiratsiya sinxronlash: git pull + `ngfw-reload`.

Alohida `modules/ha/` yaratish mumkin (kelgusida).
