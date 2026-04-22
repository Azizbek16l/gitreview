#!/usr/bin/env bash
#
# GeoIP set'ini yangilash — ngfw `geo_allowed` to'plamiga ruxsat etilgan
# mamlakatlarning CIDR bloklarini yuklaydi.
#
# Manba: ipdeny.com (ro'yxatdan o'tishsiz, kunlik yangilanadi).
#
# Foydalanish:
#   ngfw-geoip-update UZ RU KZ

set -euo pipefail

COUNTRIES=("$@")
[[ ${#COUNTRIES[@]} -gt 0 ]] || COUNTRIES=(UZ RU KZ)

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

for cc in "${COUNTRIES[@]}"; do
    cc_lower=$(echo "$cc" | tr '[:upper:]' '[:lower:]')
    url="https://www.ipdeny.com/ipblocks/data/aggregated/${cc_lower}-aggregated.zone"
    curl -fsSL "$url" >> "$TMP" || {
        echo "geoip: ${cc} ro'yxatini yuklab bo'lmadi" >&2
        exit 1
    }
done

# Har bir CIDR blokini nft sintaksisiga o'tkazamiz
{
    echo "flush set inet ngfw geo_allowed"
    echo "table inet ngfw {"
    echo "  set geo_allowed {"
    echo "    type ipv4_addr;"
    echo "    flags interval;"
    echo -n "    elements = { "
    paste -sd, "$TMP"
    echo "    }"
    echo "  }"
    echo "}"
} | nft -f -

logger -t ngfw-geoip "Updated geo_allowed: ${COUNTRIES[*]}"
