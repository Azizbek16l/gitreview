#!/usr/bin/env bash
#
# Virtual NIC offload'ni o'chirish — Hyper-V va VMware'da Suricata inline
# (NFQUEUE) rejimida paket yig'ilmasligi uchun.
#
# hv_netvsc (Hyper-V) va vmxnet3 (VMware) draiverlarida GRO/LRO/TSO yoqilgan
# bo'lsa, Suricata paketlarni noto'g'ri segmentlarda ko'radi va ba'zi qoidalar
# ishlamaydi.

set -euo pipefail

# Boshqarilishi kerak bo'lgan interfeyslar (lo, virtual bridge'lardan tashqari)
mapfile -t IFACES < <(
    ip -o link show up \
        | awk -F': ' '{print $2}' \
        | cut -d@ -f1 \
        | grep -Ev '^(lo|docker|veth|br-|virbr|tap|wg)' || true
)

for ifc in "${IFACES[@]}"; do
    [[ -e "/sys/class/net/${ifc}" ]] || continue
    driver=$(ethtool -i "$ifc" 2>/dev/null | awk -F': ' '/^driver/ {print $2}')
    case "$driver" in
        hv_netvsc|vmxnet3|e1000|e1000e|virtio_net)
            ethtool -K "$ifc" \
                gro off lro off gso off tso off \
                rx-gro-hw off rx-udp-gro-forwarding off 2>/dev/null || true
            # Promisc rejim — bridge ostidagi trunk uchun kerak bo'lishi mumkin
            # ip link set "$ifc" promisc on
            logger -t ngfw-nic-tune "offload disabled on ${ifc} (${driver})"
            ;;
    esac
done
