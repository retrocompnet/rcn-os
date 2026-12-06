#!/bin/sh
set -e

# Override raspi-alpine/builder stages/80/20-resolv.conf.sh so /etc/resolv.conf
# remains a symlink to tmpfs (/run/resolv.conf) instead of /data/etc/resolv.conf.
if [ -z "${SIMPLE_IMAGE:-}" ]; then
	ln -fs /run/resolv.conf "${ROOTFS_PATH}/etc/resolv.conf"
fi
