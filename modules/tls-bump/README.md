# TLS Bump moduli (Squid SSL interception)

HTTPS trafikni ochib, Suricata'ga plaintext ko'rsatish uchun Squid'ning
`ssl_bump` imkoniyati. **Diqqat**: CA sertifikat mijozlarga o'rnatilishi shart,
aks holda barcha HTTPS sayt "NET::ERR_CERT_AUTHORITY_INVALID" beradi.

## Arxitektura

```
Client --> Squid (port 3128, ssl_bump) --> WAN
              |                    ^
              v                    |
         splice/bump               |
              |                    |
              v                    |
         Suricata NFQUEUE (plain HTTP ko'radi)
```

## Kimga kerak

- Korporativ tarmoq (hamma mijozlar — boshqariladigan qurilmalar).
- Compliance (GDPR, PCI) uchun ichki nazorat talab qilinadi.

## Kimga **KERAK EMAS**

- BYOD, mehmon Wi-Fi (sertifikat push qilolmaysiz — MITM alert chiqadi).
- HSTS pinning qilingan saytlar (banking) — ular baribir ishlamaydi.
- Maxfiylik qonunlari qat'iy bo'lgan muhitlarda (ba'zi davlatlar).

## O'rnatish

```bash
sudo bash modules/tls-bump/install.sh
```

Keyin `/usr/local/share/ca-certificates/ngfw-ca.crt` fayli mijozlarga (GPO /
MDM orqali) o'rnatilishi kerak.

## Istisno (splice) ro'yxati

`/etc/squid/splice-domains.txt` — TLS ochilmaydigan domenlar (banking, health):

```
.bank.uz
.gov.uz
.paypal.com
.uzcard.uz
.humo.uz
```

## Xavfsizlik eslatmalari

- Squid CA'ning private key'i `/etc/squid/ssl_cert/ngfw-ca.key` — 0400, faqat
  proxy user'i o'qiy oladi.
- Har 3 yilda CA'ni rotatsiya qilish tavsiya etiladi.
- Audit log'larda plaintext URL ko'rinadi — ma'lumot saqlash siyosatini aniqlang.
