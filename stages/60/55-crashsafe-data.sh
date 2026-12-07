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

# Repair stale /data/etc overlay entries left behind by pre-v3.24 A/B upgrades
# before networking starts, without clobbering user passwords or writing to
# /data when the overlay is already clean.
cat >"${ROOTFS_PATH}/etc/init.d/rcn-overlay-hygiene" <<'EOF'
#!/sbin/openrc-run
# shellcheck shell=ash
# shellcheck disable=SC2034

name="RCN Overlay Hygiene"
description="Repair stale /etc overlay entries after A/B rootfs upgrades"

depend() {
	need localmount
	before networking
}

start() {
	ebegin "Checking /etc overlay hygiene"

	# Ensure /etc/resolv.conf points to tmpfs (/run/resolv.conf) even if an
	# older /data/etc/resolv.conf regular file shadows the lowerdir symlink.
	if [ "$(readlink /etc/resolv.conf 2>/dev/null || true)" != "/run/resolv.conf" ]; then
		if [ ! -d /etc/resolv.conf ]; then
			rm -f /etc/resolv.conf && ln -s /run/resolv.conf /etc/resolv.conf || \
				ewarn "Unable to repair /etc/resolv.conf symlink"
		fi
	fi

	# If an older /data/etc/shadow lacks 'user' while /etc/passwd defines it,
	# backfill only the missing 'user' line without modifying root or other
	# existing entries.
	if [ -f /etc/passwd ] && [ -f /etc/shadow ] && [ -f /usr/lib/rcn/user.shadow ]; then
		if grep -q '^user:' /etc/passwd && ! grep -q '^user:' /etc/shadow; then
			user_line="$(grep '^user:' /usr/lib/rcn/user.shadow | head -n 1)"
			if [ -n "${user_line}" ] && [ -w /etc/shadow ]; then
				if [ -s /etc/shadow ] && [ -n "$(tail -c 1 /etc/shadow)" ]; then
					printf '\n' >> /etc/shadow
				fi
				printf '%s\n' "${user_line}" >> /etc/shadow
			fi
		fi
	fi

	eend 0
}
EOF
chmod 0755 "${ROOTFS_PATH}/etc/init.d/rcn-overlay-hygiene"
chroot_exec rc-update add rcn-overlay-hygiene boot
