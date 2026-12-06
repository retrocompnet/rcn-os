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

mkdir -p "${ROOTFS_PATH}/etc/conf.d"
cat >"${ROOTFS_PATH}/etc/conf.d/endpoint" <<'EOF'
# RCN Endpoint OpenRC configuration (/etc/conf.d/endpoint)
#
# Coordination server gRPC address and pinned authority public key JSON:
# COORD_ADDR="coord.retrocomp.network:443"
# COORD_PUB_FILE="/data/user/coord-pub.json"
COORD_ADDR=""
COORD_PUB_FILE=""

# Optional STUN and blind relay UDP servers for NAT traversal:
# STUN_ADDR="stun.retrocomp.network:3478"
# RELAY_ADDR="relay.retrocomp.network:51822"
STUN_ADDR=""
RELAY_ADDR=""

# Fixed local WireGuard UDP listen port (matches wg0 ListenPort):
WG_LISTEN_PORT="51820"

# Optional local authoritative/forwarding DNS listener (e.g. ":53"):
DNS_LISTEN=""

# Optional TLS 1.3 / mTLS certificates for the coordination gRPC channel:
# TLS_CA="/data/user/ca.pem"
# TLS_CERT="/data/user/node.pem"
# TLS_KEY="/data/user/node.key"
TLS_CA=""
TLS_CERT=""
TLS_KEY=""

# Additional command-line flags passed verbatim to /usr/bin/endpoint:
EXTRA_ARGS=""
EOF
chmod 0644 "${ROOTFS_PATH}/etc/conf.d/endpoint"

chroot_exec rc-update add nftables default
chroot_exec rc-update add endpoint default
