#!/bin/sh
set -e

chroot_exec apk add wireguard-tools
echo wireguard >>"${ROOTFS_PATH}/etc/modules"

if [ "${OVERLAY:-false}" = "true" ] || [ -n "${SIMPLE_IMAGE:-}" ]; then
	cat >>"${ROOTFS_PATH}/etc/network/interfaces" <<'EOF'

auto wg0
iface wg0 inet manual
	pre-up ip link add wg0 type wireguard || true
	post-down ip link del wg0 || true
EOF
else
	cat >>"${ROOTFS_PATH}/etc/network/interfaces.alpine-builder" <<'EOF'

auto wg0
iface wg0 inet manual
	pre-up ip link add wg0 type wireguard || true
	post-down ip link del wg0 || true
EOF
	cp "${ROOTFS_PATH}/etc/network/interfaces.alpine-builder" "${DATAFS_PATH}/etc/network/interfaces"
fi

mkdir -p "${ROOTFS_PATH}/etc/sysctl.d"
cat >"${ROOTFS_PATH}/etc/sysctl.d/99-rcn-forward.conf" <<'EOF'
# Enable IPv4 forwarding between the WireGuard overlay (wg0) and local retro LAN (eth0).
net.ipv4.ip_forward = 1
EOF
chroot_exec rc-update add sysctl boot
