#!/bin/sh
set -e

# Ensure the persistent /data/etc overlay upperdir does not shadow immutable
# rootfs network, firewall, time-sync, or pinned-authority configuration.
if [ -n "${DATAFS_PATH:-}" ] && [ -d "${DATAFS_PATH}/etc" ]; then
	for shadowed in \
		nftables.nft \
		network/interfaces \
		chrony/chrony.conf \
		resolv.conf \
		rcn; do
		if [ -e "${DATAFS_PATH}/etc/${shadowed}" ] || [ -L "${DATAFS_PATH}/etc/${shadowed}" ]; then
			echo "ERROR: ${DATAFS_PATH}/etc/${shadowed} would shadow immutable /etc/${shadowed}." >&2
			exit 1
		fi
	done
	if [ "${OVERLAY:-false}" = "true" ] && { [ -e "${DATAFS_PATH}/etc/shadow" ] || [ -L "${DATAFS_PATH}/etc/shadow" ]; }; then
		echo "ERROR: ${DATAFS_PATH}/etc/shadow would shadow rootfs /etc/shadow." >&2
		exit 1
	fi
fi

chroot_exec apk cache clean
