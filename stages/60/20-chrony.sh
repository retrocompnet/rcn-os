#!/bin/sh
set -e

# Install chrony-nts (Alpine's plain chrony package is compiled with --disable-nts).
chroot_exec apk add --no-cache chrony-nts ca-certificates
chroot_exec rc-update del ntpd default || true
chroot_exec rc-update add chronyd default

mkdir -p "${ROOTFS_PATH}/etc/chrony"
cat >"${ROOTFS_PATH}/etc/chrony/chrony.conf" <<'EOF'
# RCN OS chrony configuration for RTC-less Raspberry Pi devices.
# Use authenticated Network Time Security (NTS) servers exclusively so
# unauthenticated NTP sources cannot outvote or spoof time.
server time.cloudflare.com iburst nts
server nts.netnod.se iburst nts
server ptbtime1.ptb.de iburst nts
server ptbtime2.ptb.de iburst nts
authselectmode require

# Allow initial NTS-KE TLS certificate validation before the clock is set on
# RTC-less Raspberry Pi boards booting from 1970-01-01.
nocerttimecheck 1

# Step the clock on any offset > 1.0s only during the first 3 boot updates
# (critical for RTC-less Pis booting from 1970, while preventing unbounded
# post-boot clock steps that could disrupt TLS/WireGuard/lease verification).
makestep 1.0 3

# Synchronize kernel RTC if an optional hardware RTC is attached.
rtcsync

# Keep the drift file in chrony's tmpfs runtime directory (/run/chrony, owned by chrony)
# to avoid SD card wear on immutable rootfs and EACCES after dropping privileges.
driftfile /run/chrony/chrony.drift
EOF
chmod 0644 "${ROOTFS_PATH}/etc/chrony/chrony.conf"
