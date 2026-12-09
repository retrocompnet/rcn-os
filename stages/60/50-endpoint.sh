#!/bin/sh
set -e

INPUT_DIR="${INPUT_PATH:-/input}"

chroot_exec apk add nftables

if [ -f "${INPUT_DIR}/endpoint" ]; then
	cp "${INPUT_DIR}/endpoint" "${ROOTFS_PATH}/usr/bin/endpoint"
	chmod 0755 "${ROOTFS_PATH}/usr/bin/endpoint"
elif [ "${ALLOW_MISSING_ENDPOINT:-0}" = "1" ]; then
	echo "WARNING: Pre-built aarch64 endpoint binary not found at ${INPUT_DIR}/endpoint (ALLOW_MISSING_ENDPOINT=1)." >&2
else
	echo "ERROR: Pre-built aarch64 endpoint binary not found at ${INPUT_DIR}/endpoint." >&2
	echo "       Cross-compile //endpoint:endpoint for linux/arm64 (or run ./build_image.sh from the monorepo," >&2
	echo "       or set ALLOW_MISSING_ENDPOINT=1 to override)." >&2
	exit 1
fi

mkdir -p "${ROOTFS_PATH}/etc/rcn" "${ROOTFS_PATH}/usr/lib/rcn"
OS_VERSION="${RCN_OS_VERSION:-dev}"
printf '%s\n' "${OS_VERSION}" >"${ROOTFS_PATH}/etc/rcn/version"
chmod 0644 "${ROOTFS_PATH}/etc/rcn/version"
printf '%s\n' "${OS_VERSION}" >"${ROOTFS_PATH}/usr/lib/rcn/version"
chmod 0644 "${ROOTFS_PATH}/usr/lib/rcn/version"

COORD_PUB_DEFAULT=""
if [ -f "${INPUT_DIR}/coord-v1.pub.json" ]; then
	cp "${INPUT_DIR}/coord-v1.pub.json" "${ROOTFS_PATH}/etc/rcn/coord-v1.pub.json"
	chmod 0644 "${ROOTFS_PATH}/etc/rcn/coord-v1.pub.json"
	COORD_PUB_DEFAULT="/etc/rcn/coord-v1.pub.json"
fi

if [ -f "${INPUT_DIR}/init.sh" ]; then
	cp "${INPUT_DIR}/init.sh" "${ROOTFS_PATH}/etc/init.d/endpoint"
	chmod 0755 "${ROOTFS_PATH}/etc/init.d/endpoint"
else
	echo "ERROR: OpenRC init script not found at ${INPUT_DIR}/init.sh" >&2
	exit 1
fi

cat >"${ROOTFS_PATH}/etc/nftables.nft" <<'EOF'
#!/usr/sbin/nft -f

table inet filter
flush table inet filter

table inet filter {
	chain input {
		type filter hook input priority 0; policy drop;

		iifname "lo" accept
		ct state established,related accept
		ct state invalid drop

		ip protocol icmp accept
		ip6 nexthdr icmpv6 accept

		# Local OOBE web UI (LAN) and read-only OpenMetrics (/metrics) / health (/api/v1/health);
		# overlay clients on wg0 are restricted to management IPv4 (10.253.0.0/16) and
		# GET/HEAD /metrics and /api/v1/health by endpoint.
		iifname "eth0" tcp dport 80 accept
		iifname "wg0" ip saddr 10.253.0.0/16 tcp dport 80 accept

		# WireGuard overlay and ML-KEM-1024 PQ PSK daemon
		udp dport 51820 accept
		udp dport 51821 accept

		# Avahi mDNS (rcn.local) on local LAN only
		iifname "eth0" udp dport 5353 accept

		# Local RCN authoritative/forwarding DNS
		iifname { "eth0", "wg0" } udp dport 53 accept
		iifname { "eth0", "wg0" } tcp dport 53 accept
	}

	chain forward {
		type filter hook forward priority 0; policy drop;

		ct state established,related accept
		ct state invalid drop

		# Permit only DNAT-translated 1:1 rcn_nat forwarding from WireGuard (wg0) to retro LAN (eth0),
		# blocking remote peers from routing directly to arbitrary private LAN hosts.
		iifname "wg0" oifname "eth0" ct status dnat accept
		iifname "eth0" oifname "wg0" accept
	}

	chain output {
		type filter hook output priority 0; policy accept;
	}
}
EOF
chmod 0644 "${ROOTFS_PATH}/etc/nftables.nft"

mkdir -p "${ROOTFS_PATH}/etc/conf.d"
cat >"${ROOTFS_PATH}/etc/conf.d/endpoint" <<EOF
# RCN Endpoint OpenRC configuration (/etc/conf.d/endpoint)
#
# Root-owned persistent state directory for endpoint.db and node keys:
DATA_PATH="/data/rcn"

# Coordination server gRPC address and pinned authority public key JSON:
# COORD_ADDR="coord.retrocomp.network:9443"
# COORD_PUB_FILE="/etc/rcn/coord-v1.pub.json"
COORD_ADDR=""
COORD_PUB_FILE="${COORD_PUB_DEFAULT}"

# Optional STUN and blind relay UDP servers for NAT traversal:
# STUN_ADDR="coord.retrocomp.network:3478"
# RELAY_ADDR="us-west.relay.retrocomp.network:51820"
STUN_ADDR=""
RELAY_ADDR=""

# Fixed local WireGuard UDP listen port (matches wg0 ListenPort) and optional
# syncconf debounce duration (e.g. "1s"):
WG_LISTEN_PORT="51820"
WG_SYNC_DEBOUNCE=""

# Optional local authoritative/forwarding DNS listener (e.g. ":53"),
# authoritative domain, and upstream RCN DNS server:
DNS_LISTEN=""
DNS_DOMAIN=""
UPSTREAM_DNS=""

# Optional TLS 1.3 / mTLS certificates and SNI override for coordination gRPC:
# TLS_CA="/etc/rcn/tls/ca.crt"
# TLS_CERT="/data/rcn/node.crt"
# TLS_KEY="/data/rcn/node.key"
# TLS_SERVER_NAME="coord.retrocomp.network"
TLS_CA=""
TLS_CERT=""
TLS_KEY=""
TLS_SERVER_NAME=""

# A/B rootfs boot confirmation via native 64-bit uboot.dat reset after the
# endpoint daemon finishes startup checks and binds its HTTP listener:
CONFIRM_BOOT="true"
UBOOT_DAT="/uboot/uboot.dat"

# Optional signed A/B OTA update overrides (defaults in endpoint:
# --ota-os-version-file=/etc/rcn/version, --ota-pub-file=COORD_PUB_FILE):
# OTA_PUB_FILE="/etc/rcn/coord-v1.pub.json"
# OTA_OS_VERSION_FILE="/etc/rcn/version"
# OTA_AUTO_APPLY="false"
# OTA_AUTO_REBOOT="false"
OTA_PUB_FILE=""
OTA_OS_VERSION_FILE=""
OTA_AUTO_APPLY="false"
OTA_AUTO_REBOOT="false"

# Additional command-line flags passed verbatim to /usr/bin/endpoint:
EXTRA_ARGS=""
EOF
chmod 0644 "${ROOTFS_PATH}/etc/conf.d/endpoint"

chroot_exec rc-update add nftables default
chroot_exec rc-update add endpoint default
