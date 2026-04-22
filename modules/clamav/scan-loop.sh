#!/usr/bin/env bash
#
# Suricata ekstraktsiya qilgan fayllarni ClamAV orqali skanerlash.
# Zararli topilsa:
#   1. EVE loggga xabar yoziladi
#   2. Fayl karantinga ko'chiriladi
#   3. Manba IP nftables blacklist'ga 24 soatga qo'shiladi

set -euo pipefail

STORE=/var/lib/suricata/files
QUARANTINE=/var/lib/suricata/quarantine
LOG=/var/log/suricata/clamav.log

mkdir -p "$QUARANTINE"
touch "$LOG"

extract_src_ip() {
    # Har bir fayl yonida .json fileinfo keladi (Suricata write-fileinfo)
    local meta="$1"
    jq -r '.src_ip // empty' "$meta" 2>/dev/null
}

process_file() {
    local f="$1"
    [[ -f "$f" ]] || return 0
    [[ "$f" == *.json ]] && return 0

    local result
    result=$(clamdscan --no-summary --fdpass "$f" 2>/dev/null || true)

    if [[ "$result" == *"FOUND"* ]]; then
        local sig=${result##*: }
        sig=${sig% FOUND}
        local meta="${f}.json"
        local src
        src=$(extract_src_ip "$meta" 2>/dev/null || echo "unknown")
        local ts
        ts=$(date -Is)

        printf '{"timestamp":"%s","event":"malware","file":"%s","signature":"%s","src_ip":"%s"}\n' \
            "$ts" "$f" "$sig" "$src" >> "$LOG"

        # Karantin
        mv "$f" "$QUARANTINE/" 2>/dev/null || true
        [[ -f "$meta" ]] && mv "$meta" "$QUARANTINE/" 2>/dev/null || true

        # Blacklist (agar IP bor bo'lsa va RFC1918 emas)
        if [[ -n "$src" && "$src" != "unknown" ]]; then
            if ! [[ "$src" =~ ^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.) ]]; then
                nft add element inet ngfw blacklist4 "{ $src timeout 24h }" 2>/dev/null \
                    || true
                logger -t ngfw-clamscan "blocked ${src} — malware: ${sig}"
            fi
        fi
    else
        # Toza fayl — o'chirib tashlaymiz (disk to'lib ketmasin)
        rm -f "$f" "${f}.json"
    fi
}

# Inotify orqali yangi fayllarni kuzatamiz
inotifywait -m -e close_write,moved_to --format '%w%f' "$STORE" \
    | while read -r path; do
        process_file "$path" &
    done
