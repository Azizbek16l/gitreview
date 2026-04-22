# NGFW Threat Model

## Himoya qilinayotgan aktivlar

| Aktiv | Joy | Tahdid darajasi |
|-------|-----|-----------------|
| Foydalanuvchi ma'lumotlari | LAN (10.10.10.0/24) | Yuqori |
| Ishlab chiqarish DB | DMZ (10.10.20.0/24) | Kritik |
| Maxfiy hujjatlar | Fayl serverlari | Yuqori |
| API kalitlar / parollar | Har yerda | Kritik |
| Boshqaruv interfeysi | MGMT (10.10.99.0/24) | Kritik |

## Hujum vektorlari va qarshi choralar

| Hujum | Bu NGFW himoyasi |
|-------|------------------|
| **Internet'dan port scan** | nftables scanner set, 10s ichida 20+ SYN → drop, 6h ban |
| **DDoS (SYN flood)** | `tcp_syncookies`, `tcp_max_syn_backlog`, per-IP limit |
| **Exploit (CVE, Log4Shell)** | Suricata + ET Open IPS, custom local.rules |
| **Malware C2** | IPS signature + DNS anomali + ClamAV fayl skan |
| **Brute-force (SSH, RDP)** | Suricata threshold + fail2ban + ssh_bans set |
| **Insider data exfiltration** | DLP qoidalari: PAN, secrets, private keys, IBAN |
| **Shadow IT (tg/wetransfer)** | L7 filter: SNI + Host + URL path bloklash |
| **Kripto-miner (LAN ichida)** | Stratum port bloki + stratum protokol signature |
| **Lateral movement (DMZ→LAN)** | Zone policy: DMZ → LAN = DROP |
| **ARP spoofing (LAN ichida)** | Bu qatlam emas — switch port security kerak |
| **Wi-Fi rogue AP** | Bu qatlam emas — WIPS kerak |
| **Physical access** | Bu qatlam emas — server xonasi, BIOS/UEFI parol |

## Himoya qatlamlari matritsasi

```
             | Internet | DMZ  | LAN  | MGMT | Guest |
─────────────┼──────────┼──────┼──────┼──────┼───────┤
Internet  -> |   ---    | DNAT |  ✗   |  ✗   |   ✗   |
DMZ       -> |   443+   |  ✓   |  ✗   |  ✗   |   ✗   |
LAN       -> | IPS+DLP  | 80/443|  ✓   |  ✗   |   ✗   |
MGMT      -> |   all    |  ✓   |  ✓   |  ✓   |   ✓   |
Guest     -> | IPS only |  ✗   |  ✗   |  ✗   |   ✓   |
```

## Xavf va kamchiliklar

1. **HTTPS ichidagi payload** — TLS bump yoqilmagan bo'lsa, HTTPS ichida
   ketayotgan malware IPS ko'ra olmaydi. Faqat SNI/JA3 aniqlanadi.
2. **Zero-day** — signature-based IPS 0-day'ni topmaydi. ML-based anomaly
   qo'shimcha kerak (Zeek + ML modellar).
3. **Encrypted DNS (DoH/DoT)** — mijoz DoH ishlatsa, DNS bloklash ishlamaydi.
   `firefox.settings.services.mozilla.com` va boshqa DoH resolverlarini
   bloklash kerak.
4. **IPS bypass (fragmentation, TTL trick)** — Suricata'ning `stream.reassembly`
   va `decoder` moduli bularni ko'p qismini tutadi, lekin 100% emas.
5. **Fail-open rejim** — Suricata yiqilsa, trafik IPS'siz o'tadi. `fail-open: no`
   qo'yib qat'iylashtirish mumkin, lekin bu biznesni to'xtatishi mumkin.

## Monitoring va incident response

1. Har soatiga **eve.json**'ni SIEM'ga yuborish.
2. `priority:1` alert'lar → darhol alert (SMS/Slack).
3. `signature_id >= 9000000` (DLP) → DPO/Security team.
4. Quarantine ko'paysa (ClamAV) → endpoint compromise, ehtimol.
5. `ngfw-top-alerts` kunlik dashboard.

## Cheklashlar

- NGFW bu hostlar ichidagi zararli faoliyat (privilege escalation,
  in-memory malware) ga qarshi **himoya qilmaydi**. Endpoint EDR kerak.
- NGFW WAF emas — DMZ'dagi veb-ilovalar uchun ModSecurity / nginx'ga `lua`
  resty-waf yoki alohida WAF (Cloudflare, ngx_waf) qo'yish tavsiya etiladi.
- NGFW SIEM emas — eve.json'ni markazlashgan log platformga yuboring.
