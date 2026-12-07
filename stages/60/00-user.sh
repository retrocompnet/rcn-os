#!/bin/sh
set -e

chroot_exec adduser -D -g "User" -h /data/user user user
chroot_exec addgroup user wheel
echo 'user:user' | chroot_exec chpasswd

chroot_exec apk add sudo

# Preserve the default rootfs shadow entry for 'user' on the immutable rootfs
# so boot-time overlay hygiene can backfill it if an older /data/etc/shadow
# from a prior OS release shadows /etc/shadow without a 'user' entry.
mkdir -p "${ROOTFS_PATH}/usr/lib/rcn"
grep '^user:' "${ROOTFS_PATH}/etc/shadow" >"${ROOTFS_PATH}/usr/lib/rcn/user.shadow"
chmod 0600 "${ROOTFS_PATH}/usr/lib/rcn/user.shadow"

if [ -n "${DATAFS_PATH:-}" ]; then
	if [ "${OVERLAY:-false}" = "true" ]; then
		# Stage 20 copies /etc/shadow to datafs before this script adds 'user';
		# remove it so the /etc overlay exposes the rootfs shadow until modified.
		rm -f "${DATAFS_PATH}/etc/shadow"
	elif [ -d "${DATAFS_PATH}/etc" ]; then
		cp "${ROOTFS_PATH}/etc/shadow" "${DATAFS_PATH}/etc/shadow"
	fi
fi

# Move user data to datafs
cp -a "$ROOTFS_PATH"/data/user "$DATAFS_PATH"/
rm -rf "$ROOTFS_PATH"/data/user

# Provision a root-only data directory for the endpoint daemon so unprivileged
# 'user' cannot tamper with or symlink-attack endpoint state on /data.
install -d -o 0 -g 0 -m 0700 "${DATAFS_PATH}/rcn"
