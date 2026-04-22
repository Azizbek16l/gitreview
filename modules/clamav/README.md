# Anti-malware modul (ClamAV)

Suricata HTTP/SMB/FTP orqali o'tayotgan fayllarni ekstrakt qiladi, ClamAV
ularni skan qiladi. Infectsiya topilsa — IP blacklist'ga qo'shiladi.

## Arxitektura

```
Traffic --> Suricata (file-extraction)
              |
              v
         /var/lib/suricata/files/*.bin
              |
              v (inotifywait)
          clamdscan --> log --> nft add element ngfw blacklist4 {IP}
```

## O'rnatish

```bash
sudo bash modules/clamav/install.sh
sudo systemctl enable --now clamav-daemon clamav-freshclam ngfw-clamscan
```

## Sozlamalar

- Signatures yangilash: `clamav-freshclam` (soatiga 1 marta, default)
- Fayl kvota: maksimal 50 MB (suricata.yaml'da)
- CPU limit: ClamAV threadini 2 tagacha cheklash (`ConcurrentDatabaseReload no`)
