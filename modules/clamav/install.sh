#!/usr/bin/env bash
# ClamAV o'rnatish va Suricata bilan integratsiya
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "root kerak"; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y --no-install-recommends \
    clamav clamav-daemon clamav-freshclam inotify-tools

# Suricata'ga file-extraction yoqish (suricata.yaml'ga append)
cat > /etc/suricata/conf.d/file-extract.yaml <<'EOF'
outputs:
  - file-store:
      version: 2
      enabled: yes
      dir: /var/lib/suricata/files
      force-filestore: no
      stream-depth: 10mb
      write-fileinfo: yes
      force-magic: yes
      force-hash: [sha256]
EOF

mkdir -p /var/lib/suricata/files
chown suricata:suricata /var/lib/suricata/files 2>/dev/null || true

# Skanerni ishga tushiradigan service
install -m 0755 "$(dirname "$0")/scan-loop.sh" /usr/local/sbin/ngfw-clamscan
install -m 0644 "$(dirname "$0")/ngfw-clamscan.service" /etc/systemd/system/ngfw-clamscan.service
systemctl daemon-reload

# Freshclam (yangilanishlar)
freshclam --quiet || true

echo "ClamAV moduli o'rnatildi. Enable qilish uchun:"
echo "  systemctl enable --now clamav-daemon clamav-freshclam ngfw-clamscan"
