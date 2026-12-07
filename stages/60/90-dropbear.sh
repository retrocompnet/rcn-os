#!/bin/sh
set -e

chroot_exec rc-update delete dropbear default || true
chroot_exec apk del dropbear
rm -rf "${DATAFS_PATH}"/etc/dropbear
