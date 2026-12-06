#!/bin/sh
set -e

chroot_exec apk add --no-cache chrony ca-certificates
chroot_exec rc-update del ntpd default || true
chroot_exec rc-update add chronyd default

mkdir -p "${ROOTFS_PATH}/etc/chrony"
cat >"${ROOTFS_PATH}/etc/chrony/chrony.conf" <<'EOF'
# RCN OS chrony configuration for RTC-less Raspberry Pi devices.
pool pool.ntp.org iburst

# Step the clock on any offset > 1.0s at any time (critical for RTC-less Pis
# booting from 1970 before TLS/WireGuard handshakes).
makestep 1.0 -1

# Synchronize kernel RTC if an optional hardware RTC is attached.
rtcsync

# Keep the drift file in tmpfs (/run) to avoid SD card wear on immutable rootfs.
driftfile /run/chrony.drift
EOF
chmod 0644 "${ROOTFS_PATH}/etc/chrony/chrony.conf"
