#!/usr/bin/env bash
#
# NGFW installer — Ubuntu Server 22.04 / 24.04 (core / minimal)
# Hyper-V va VMware virtualizatsiya muhiti uchun moslashgan.
#
# Bajaradi:
#   1. Kerakli paketlarni o'rnatadi (nftables, suricata, jq, ...).
#   2. Kernel parametrlarini sozlaydi (ip_forward, rp_filter, conntrack).
#   3. Hypervisor turini aniqlaydi (Hyper-V / VMware / bare-metal).
#   4. Firewall, Suricata va DLP konfiguratsiyalarini joylashtiradi.
#   5. systemd unit'larini yoqib, IPS'ni NFQUEUE rejimiga ulaydi.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log()  { printf '\033[1;32m[+]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "root huquqi kerak: sudo $0"

# ---------------------------------------------------------------------------
# 1. OS tekshiruvi
# ---------------------------------------------------------------------------
. /etc/os-release
[[ "${ID:-}" == "ubuntu" ]] || die "Faqat Ubuntu qo'llab-quvvatlanadi (topildi: ${ID:-?})"
case "${VERSION_ID:-}" in
    22.04|24.04) log "Ubuntu ${VERSION_ID} aniqlandi" ;;
    *) warn "Sinovdan o'tmagan Ubuntu versiyasi: ${VERSION_ID}" ;;
esac

# ---------------------------------------------------------------------------
# 2. Hypervisor aniqlash
# ---------------------------------------------------------------------------
HV="bare-metal"
if command -v systemd-detect-virt >/dev/null 2>&1; then
    case "$(systemd-detect-virt)" in
        microsoft) HV="hyperv" ;;
        vmware)    HV="vmware" ;;
        kvm|qemu)  HV="kvm" ;;
        none)      HV="bare-metal" ;;
        *)         HV="unknown" ;;
    esac
fi
log "Hypervisor: ${HV}"

# ---------------------------------------------------------------------------
# 3. Paketlar
# ---------------------------------------------------------------------------
export DEBIAN_FRONTEND=noninteractive
log "apt update & paketlarni o'rnatish"
apt-get update -qq
apt-get install -y --no-install-recommends \
    nftables conntrack \
    suricata suricata-update \
    jq curl ca-certificates \
    ethtool iproute2 bridge-utils vlan \
    tcpdump \
    fail2ban \
    unattended-upgrades \
    rsyslog logrotate

# Hypervisor-specific tools
case "$HV" in
    hyperv)
        log "Hyper-V integratsiya utilitalari"
        apt-get install -y --no-install-recommends \
            linux-tools-virtual linux-cloud-tools-virtual \
            hv-kvp-daemon-init || warn "hv-tools o'rnatib bo'lmadi"
        ;;
    vmware)
        log "VMware open-vm-tools"
        apt-get install -y --no-install-recommends open-vm-tools || true
        ;;
esac

# ---------------------------------------------------------------------------
# 4. Kernel parametrlari
# ---------------------------------------------------------------------------
log "Kernel sysctl parametrlari"
install -m 0644 "${REPO_DIR}/install/sysctl-ngfw.conf" /etc/sysctl.d/99-ngfw.conf
sysctl --system >/dev/null

# nf_conntrack modulini kattaroq hash table bilan yuklash
install -m 0644 "${REPO_DIR}/install/modprobe-ngfw.conf" /etc/modprobe.d/ngfw.conf
modprobe nf_conntrack hashsize=131072 || true

# NFQUEUE modulini yuklash
for mod in nfnetlink_queue xt_NFQUEUE nft_queue; do
    modprobe "${mod}" 2>/dev/null || true
done
printf 'nfnetlink_queue\nnft_queue\n' > /etc/modules-load.d/ngfw.conf

# ---------------------------------------------------------------------------
# 5. Firewall konfiguratsiyasi
# ---------------------------------------------------------------------------
log "nftables ruleset joylashtirish"
install -m 0640 "${REPO_DIR}/firewall/nftables.conf" /etc/nftables.conf
install -d -m 0750 /etc/nftables.d
install -m 0640 "${REPO_DIR}/firewall/zones.nft" /etc/nftables.d/zones.nft
install -m 0640 "${REPO_DIR}/firewall/policies.nft" /etc/nftables.d/policies.nft

nft -c -f /etc/nftables.conf \
    || die "nftables ruleset sintaksis xatosi"

# ---------------------------------------------------------------------------
# 6. Suricata (IPS) konfiguratsiyasi
# ---------------------------------------------------------------------------
log "Suricata IPS konfiguratsiyasi"
install -d -m 0755 /etc/suricata /var/lib/suricata/rules /var/log/suricata
install -m 0640 "${REPO_DIR}/suricata/suricata.yaml"  /etc/suricata/suricata.yaml
install -m 0640 "${REPO_DIR}/suricata/threshold.config" /etc/suricata/threshold.config
install -m 0640 "${REPO_DIR}/suricata/classification.config" /etc/suricata/classification.config
install -m 0640 "${REPO_DIR}/suricata/rules/dlp.rules"   /etc/suricata/rules/dlp.rules
install -m 0640 "${REPO_DIR}/suricata/rules/local.rules" /etc/suricata/rules/local.rules

# suricata-update: ET Open + mahalliy qoidalar
log "Suricata qoidalarini yangilash (ET Open)"
suricata-update update-sources >/dev/null 2>&1 || true
suricata-update enable-source et/open >/dev/null 2>&1 || true
suricata-update --no-test || warn "suricata-update oxirigacha bajarilmadi (keyinroq qayta urining)"

# Konfiguratsiya validatsiyasi
suricata -T -c /etc/suricata/suricata.yaml -v \
    || die "Suricata konfiguratsiyasi noto'g'ri"

# ---------------------------------------------------------------------------
# 7. systemd unitlari
# ---------------------------------------------------------------------------
log "systemd unit'lari"
install -m 0644 "${REPO_DIR}/systemd/ngfw-ips.service"       /etc/systemd/system/ngfw-ips.service
install -m 0644 "${REPO_DIR}/systemd/ngfw-firewall.service"  /etc/systemd/system/ngfw-firewall.service
install -m 0644 "${REPO_DIR}/systemd/ngfw-update.timer"      /etc/systemd/system/ngfw-update.timer
install -m 0644 "${REPO_DIR}/systemd/ngfw-update.service"    /etc/systemd/system/ngfw-update.service
systemctl daemon-reload

systemctl enable ngfw-firewall.service ngfw-ips.service ngfw-update.timer
systemctl enable nftables.service

# ---------------------------------------------------------------------------
# 8. Yordamchi skriptlar
# ---------------------------------------------------------------------------
install -m 0755 "${REPO_DIR}/scripts/ngfw-reload"  /usr/local/sbin/ngfw-reload
install -m 0755 "${REPO_DIR}/scripts/ngfw-status"  /usr/local/sbin/ngfw-status
install -m 0755 "${REPO_DIR}/scripts/ngfw-backup"  /usr/local/sbin/ngfw-backup

# ---------------------------------------------------------------------------
# 9. Hypervisor tuning (NIC offload muammolarini oldini olish)
# ---------------------------------------------------------------------------
if [[ "$HV" == "hyperv" || "$HV" == "vmware" ]]; then
    log "Virtual NIC offload sozlamalari (IPS inline uchun)"
    install -m 0755 "${REPO_DIR}/install/nic-tune.sh" /usr/local/sbin/ngfw-nic-tune
    install -m 0644 "${REPO_DIR}/systemd/ngfw-nic-tune.service" \
        /etc/systemd/system/ngfw-nic-tune.service
    systemctl daemon-reload
    systemctl enable ngfw-nic-tune.service
fi

log "O'rnatish yakunlandi."
cat <<'EOF'

Keyingi qadamlar:
  1. WAN/LAN interfeys nomlarini tahrirlang:
         /etc/nftables.d/zones.nft
  2. (Ixtiyoriy) Netplan konfiguratsiyasini ko'chiring:
         cp netplan/01-ngfw.yaml /etc/netplan/ && netplan apply
  3. Servislarni ishga tushiring:
         systemctl start ngfw-firewall ngfw-ips
         ngfw-status
  4. Log'larni kuzating:
         journalctl -fu ngfw-ips
         tail -f /var/log/suricata/eve.json | jq .
EOF
