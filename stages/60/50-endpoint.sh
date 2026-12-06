#!/bin/sh
set -e

INPUT_DIR="${INPUT_PATH:-/input}"

chroot_exec apk add nftables

if [ -f "${INPUT_DIR}/endpoint" ]; then
	cp "${INPUT_DIR}/endpoint" "${ROOTFS_PATH}/usr/bin/endpoint"
	chmod 0755 "${ROOTFS_PATH}/usr/bin/endpoint"
else
	echo "WARNING: Pre-built aarch64 endpoint binary not found at ${INPUT_DIR}/endpoint." >&2
	echo "         Cross-compile endpoint for linux/arm64 (CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -o rcn-os/endpoint ./endpoint)" >&2
	echo "         and place it at rcn-os/endpoint before running build_image.sh." >&2
fi

if [ -f "${INPUT_DIR}/init.sh" ]; then
	cp "${INPUT_DIR}/init.sh" "${ROOTFS_PATH}/etc/init.d/endpoint"
	chmod 0755 "${ROOTFS_PATH}/etc/init.d/endpoint"
else
	echo "ERROR: OpenRC init script not found at ${INPUT_DIR}/init.sh" >&2
	exit 1
fi

chroot_exec rc-update add nftables default
chroot_exec rc-update add endpoint default
