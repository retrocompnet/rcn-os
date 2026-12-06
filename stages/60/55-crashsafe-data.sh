#!/bin/sh
set -e

FSTAB="${ROOTFS_PATH}/etc/fstab"
DATA_OPTS="defaults,noatime,nodiratime,data=journal,commit=1,errors=remount-ro"

if [ ! -f "${FSTAB}" ]; then
	echo "ERROR: ${FSTAB} not found; cannot harden /data mount options." >&2
	exit 1
fi

TMP_FSTAB="${FSTAB}.tmp"
awk -v opts="${DATA_OPTS}" '
	/^[[:space:]]*[^#]/ && $2 == "/data" && $3 == "ext4" {
		$4 = opts
	}
	{ print }
' "${FSTAB}" >"${TMP_FSTAB}"
mv "${TMP_FSTAB}" "${FSTAB}"

if ! grep -Eq "^[[:space:]]*[^#][^[:space:]]+[[:space:]]+/data[[:space:]]+ext4[[:space:]]+${DATA_OPTS}([[:space:]]|$)" "${FSTAB}"; then
	echo "ERROR: Failed to harden /data ext4 mount options in ${FSTAB}." >&2
	exit 1
fi

# Direct DHCP resolver updates to tmpfs (/run/resolv.conf) so DHCP renewals
# never write to the persistent /data partition on SD card.
mkdir -p "${ROOTFS_PATH}/etc/udhcpc"
cat >"${ROOTFS_PATH}/etc/udhcpc/udhcpc.conf" <<'EOF'
RESOLV_CONF=/run/resolv.conf
EOF
chmod 0644 "${ROOTFS_PATH}/etc/udhcpc/udhcpc.conf"
ln -fs /run/resolv.conf "${ROOTFS_PATH}/etc/resolv.conf"
