#!/bin/sh
set -e

FSTAB="${ROOTFS_PATH}/etc/fstab"
TMPFS_ENTRY="tmpfs /var/log tmpfs defaults,noatime,nosuid,nodev,noexec,mode=0755,size=32m 0 0"

mkdir -p "${ROOTFS_PATH}/var/log"
touch "${FSTAB}"

if ! grep -Eq '^[[:space:]]*[^#][^[:space:]]+[[:space:]]+/var/log[[:space:]]' "${FSTAB}"; then
	cat >>"${FSTAB}" <<EOF
# Keep runtime logs in RAM to preserve SD card longevity on the immutable rootfs.
${TMPFS_ENTRY}
EOF
fi
