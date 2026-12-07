#!/sbin/openrc-run
# shellcheck shell=ash
# shellcheck disable=SC2034

name="RCN Endpoint"
description="Retrocomp Network endpoint daemon and management UI"

command="/usr/bin/endpoint"
command_args="--data-path ${DATA_PATH:-/data/user} --listen ${LISTEN:-:80} --wg-iface ${WG_IFACE:-wg0} --lan-iface ${LAN_IFACE:-eth0}"

if [ -n "${COORD_ADDR:-}" ]; then
	command_args="${command_args} --coord-addr ${COORD_ADDR}"
	if [ -n "${COORD_PUB_FILE:-}" ]; then
		command_args="${command_args} --coord-pub-file ${COORD_PUB_FILE}"
	fi
fi
if [ -n "${STUN_ADDR:-}" ]; then
	command_args="${command_args} --stun-addr ${STUN_ADDR}"
fi
if [ -n "${RELAY_ADDR:-}" ]; then
	command_args="${command_args} --relay-addr ${RELAY_ADDR}"
fi
if [ -n "${WG_LISTEN_PORT:-}" ]; then
	command_args="${command_args} --wg-listen-port ${WG_LISTEN_PORT}"
fi
if [ -n "${WG_SYNC_DEBOUNCE:-}" ]; then
	command_args="${command_args} --wg-sync-debounce ${WG_SYNC_DEBOUNCE}"
fi
if [ -n "${DNS_LISTEN:-}" ]; then
	command_args="${command_args} --dns-listen ${DNS_LISTEN}"
fi
if [ -n "${DNS_DOMAIN:-}" ]; then
	command_args="${command_args} --dns-domain ${DNS_DOMAIN}"
fi
if [ -n "${UPSTREAM_DNS:-}" ]; then
	command_args="${command_args} --upstream-dns ${UPSTREAM_DNS}"
fi
if [ -n "${TLS_CA:-}" ]; then
	command_args="${command_args} --tls-ca ${TLS_CA}"
fi
if [ -n "${TLS_CERT:-}" ]; then
	command_args="${command_args} --tls-cert ${TLS_CERT}"
fi
if [ -n "${TLS_KEY:-}" ]; then
	command_args="${command_args} --tls-key ${TLS_KEY}"
fi
if [ -n "${TLS_SERVER_NAME:-}" ]; then
	command_args="${command_args} --tls-server-name ${TLS_SERVER_NAME}"
fi
if [ "${CONFIRM_BOOT:-false}" = "true" ]; then
	command_args="${command_args} --confirm-boot"
fi
if [ -n "${UBOOT_DAT:-}" ]; then
	command_args="${command_args} --uboot-dat ${UBOOT_DAT}"
fi
EFFECTIVE_OTA_PUB_FILE="${OTA_PUB_FILE:-}"
if [ -z "${EFFECTIVE_OTA_PUB_FILE}" ] && [ -z "${COORD_ADDR:-}" ] && [ -n "${COORD_PUB_FILE:-}" ]; then
	EFFECTIVE_OTA_PUB_FILE="${COORD_PUB_FILE}"
fi
if [ -n "${EFFECTIVE_OTA_PUB_FILE}" ]; then
	command_args="${command_args} --ota-pub-file ${EFFECTIVE_OTA_PUB_FILE}"
fi
if [ -n "${OTA_OS_VERSION_FILE:-}" ]; then
	command_args="${command_args} --ota-os-version-file ${OTA_OS_VERSION_FILE}"
fi
if [ "${OTA_AUTO_APPLY:-false}" = "true" ]; then
	command_args="${command_args} --ota-auto-apply"
fi
if [ "${OTA_AUTO_REBOOT:-false}" = "true" ]; then
	command_args="${command_args} --ota-auto-reboot"
fi
if [ -n "${EXTRA_ARGS:-}" ]; then
	command_args="${command_args} ${EXTRA_ARGS}"
fi

command_background=true
pidfile="/run/${RC_SVCNAME}.pid"
output_log="/var/log/endpoint.log"
error_log="/var/log/endpoint.log"

depend() {
	use logger dns chronyd avahi-daemon
	need net
	after firewall nftables chronyd
}

start_pre() {
	checkpath -d -m 0755 /var/log
	checkpath -f -m 0644 "${output_log}"
}
