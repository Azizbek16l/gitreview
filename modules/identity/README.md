# Identity-aware policy moduli

IP-manzil o'rniga **foydalanuvchi / guruh** asosida siyosat qo'llash.
freeRADIUS / Active Directory integratsiyasi.

## Ishlash sxemasi

```
User logs in (802.1X / captive portal / AD)
       |
       v
  RADIUS accounting  --> ngfw-id-agent --> nft map {user_ip -> group}
                                              |
                                              v
                          nftables meta mark == group_id
                                              |
                                              v
                          chain 'user_policy' (per-group rule set)
```

## O'rnatish variantlari

### A. RADIUS accounting (802.1X tarmoqlar)

Switch/WLC RADIUS accounting'ni NGFW'ga yuboradi. `ngfw-id-agent` har
`Acct-Start` paket kelganda `(user, framed-ip, group)` yozuvini nftables
mapiga qo'shadi.

```bash
sudo bash modules/identity/install.sh --radius
```

### B. Active Directory (Samba winbind)

NGFW AD domainga qo'shiladi, `wbinfo` orqali foydalanuvchi -> SID mapping
oladi. Windows login event (Security 4624) syslog orqali NGFW'ga uzatiladi.

```bash
sudo bash modules/identity/install.sh --ad domain=corp.local
```

### C. Captive portal (mehmonlar / BYOD)

`hostapd` yoki nginx + PHP login sahifasi — muvaffaqiyatli login'da mijoz IP
`authenticated_users` setiga qo'shiladi.

## Policy misoli (nftables)

```nft
table inet ngfw {
    # User -> group mapping (ngfw-id-agent to'ldiradi)
    map user_group {
        type ipv4_addr : mark
        elements = {
            10.10.10.50 : 100,   # aziz@corp — group "admin"
            10.10.10.51 : 200,   # mehmon    — group "guest"
        }
    }

    chain forward {
        # IP bo'yicha group mark
        ip saddr vmap @user_group jump group_policy
    }

    chain group_policy {
        meta mark 100 accept                      # admin — hamma yerga
        meta mark 200 oifname "eth0" accept       # guest — faqat internet
        meta mark 200 drop                        # guest — LAN'ga yo'q
    }
}
```
