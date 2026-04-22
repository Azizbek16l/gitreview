#!/usr/bin/env bash
# Identity-aware modul — RADIUS accounting listener
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "root kerak"; exit 1; }

MODE=${1:---radius}
shift || true

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq

case "$MODE" in
    --radius)
        apt-get install -y --no-install-recommends freeradius-utils python3-pyrad python3-pip
        install -m 0755 "$(dirname "$0")/id-agent.py" /usr/local/sbin/ngfw-id-agent
        install -m 0644 "$(dirname "$0")/ngfw-id-agent.service" /etc/systemd/system/
        install -m 0640 "$(dirname "$0")/id-agent.yaml" /etc/ngfw/id-agent.yaml
        mkdir -p /etc/ngfw
        systemctl daemon-reload
        echo "RADIUS accounting agentini yoqish: systemctl enable --now ngfw-id-agent"
        ;;
    --ad)
        apt-get install -y --no-install-recommends \
            samba winbind libnss-winbind libpam-winbind krb5-user
        echo "AD integratsiyasi uchun /etc/samba/smb.conf va /etc/krb5.conf"
        echo "fayllarini domen nomiga moslab tahrirlang."
        ;;
    *)
        echo "Noma'lum rejim: $MODE"
        exit 2
        ;;
esac
