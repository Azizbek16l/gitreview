#!/usr/bin/env bash
# TLS bump (Squid) moduli — mijoz tomonida CA sertifikati talab qiladi!
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "root kerak"; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y --no-install-recommends squid-openssl ssl-cert

CA_DIR=/etc/squid/ssl_cert
mkdir -p "$CA_DIR"
chown proxy:proxy "$CA_DIR"
chmod 700 "$CA_DIR"

# CA generate (3 yil amal qiladi)
if [[ ! -f "$CA_DIR/ngfw-ca.key" ]]; then
    openssl req -new -newkey rsa:4096 -sha256 -days 1095 -nodes -x509 \
        -subj "/CN=NGFW Internal CA/O=NGFW/OU=Security" \
        -keyout "$CA_DIR/ngfw-ca.key" \
        -out    "$CA_DIR/ngfw-ca.crt"
    chmod 400 "$CA_DIR/ngfw-ca.key"
    chown proxy:proxy "$CA_DIR/ngfw-ca.key" "$CA_DIR/ngfw-ca.crt"

    # Hosting OS uchun ham trust store'ga qo'shamiz
    cp "$CA_DIR/ngfw-ca.crt" /usr/local/share/ca-certificates/ngfw-ca.crt
    update-ca-certificates >/dev/null
fi

# SSL DB init
if [[ ! -d "$CA_DIR/db" ]]; then
    /usr/lib/squid/security_file_certgen -c -s "$CA_DIR/db" -M 20MB
    chown -R proxy:proxy "$CA_DIR/db"
fi

# Konfiguratsiya
install -m 0640 -o proxy -g proxy "$(dirname "$0")/squid.conf" /etc/squid/squid.conf
install -m 0644 "$(dirname "$0")/splice-domains.txt" /etc/squid/splice-domains.txt

systemctl enable squid
systemctl restart squid

echo "Squid TLS-bump ishga tushdi. CA sertifikat: $CA_DIR/ngfw-ca.crt"
echo "Mijoz qurilmalarga push qiling (GPO/MDM)."
