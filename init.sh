#!/sbin/openrc-run
# shellcheck shell=ash
# shellcheck disable=SC2034

name="RCN Endpoint"
description="Retrocomp Network endpoint daemon and management UI"

command="/usr/bin/endpoint"
command_args=""

# Append a single argument safely POSIX single-quoted for OpenRC's eval of command_args.
rcn_append_arg() {
	_arg="$1"
	_quoted=""
	while :; do
		case "${_arg}" in
			*"'"*)
				_quoted="${_quoted}${_arg%%\'*}'\\''"
				_arg="${_arg#*\'}"
				;;
			*)
				_quoted="${_quoted}${_arg}"
				break
				;;
		esac
	done
	if [ -n "${command_args}" ]; then
		command_args="${command_args} '${_quoted}'"
	else
		command_args="'${_quoted}'"
	fi
}

rcn_append_flag() {
	rcn_append_arg "$1"
	rcn_append_arg "$2"
}

rcn_append_flag --data-path "${DATA_PATH:-/data/rcn}"
rcn_append_flag --listen "${LISTEN:-:80}"
rcn_append_flag --wg-iface "${WG_IFACE:-wg0}"
rcn_append_flag --lan-iface "${LAN_IFACE:-eth0}"

if [ -n "${COORD_ADDR:-}" ]; then
	rcn_append_flag --coord-addr "${COORD_ADDR}"
	if [ -n "${COORD_PUB_FILE:-}" ]; then
		rcn_append_flag --coord-pub-file "${COORD_PUB_FILE}"
	fi
fi
if [ -n "${STUN_ADDR:-}" ]; then
	rcn_append_flag --stun-addr "${STUN_ADDR}"
fi
if [ -n "${RELAY_ADDR:-}" ]; then
	rcn_append_flag --relay-addr "${RELAY_ADDR}"
fi
if [ -n "${WG_LISTEN_PORT:-}" ]; then
	rcn_append_flag --wg-listen-port "${WG_LISTEN_PORT}"
fi
if [ -n "${WG_SYNC_DEBOUNCE:-}" ]; then
	rcn_append_flag --wg-sync-debounce "${WG_SYNC_DEBOUNCE}"
fi
if [ -n "${DNS_LISTEN:-}" ]; then
	rcn_append_flag --dns-listen "${DNS_LISTEN}"
fi
if [ -n "${DNS_DOMAIN:-}" ]; then
	rcn_append_flag --dns-domain "${DNS_DOMAIN}"
fi
if [ -n "${UPSTREAM_DNS:-}" ]; then
	rcn_append_flag --upstream-dns "${UPSTREAM_DNS}"
fi
if [ -n "${TLS_CA:-}" ]; then
	rcn_append_flag --tls-ca "${TLS_CA}"
fi
if [ -n "${TLS_CERT:-}" ]; then
	rcn_append_flag --tls-cert "${TLS_CERT}"
fi
if [ -n "${TLS_KEY:-}" ]; then
	rcn_append_flag --tls-key "${TLS_KEY}"
fi
if [ -n "${TLS_SERVER_NAME:-}" ]; then
	rcn_append_flag --tls-server-name "${TLS_SERVER_NAME}"
fi
if [ "${CONFIRM_BOOT:-false}" = "true" ]; then
	rcn_append_arg --confirm-boot
fi
if [ -n "${UBOOT_DAT:-}" ]; then
	rcn_append_flag --uboot-dat "${UBOOT_DAT}"
fi
EFFECTIVE_OTA_PUB_FILE="${OTA_PUB_FILE:-}"
if [ -z "${EFFECTIVE_OTA_PUB_FILE}" ] && [ -z "${COORD_ADDR:-}" ] && [ -n "${COORD_PUB_FILE:-}" ]; then
	EFFECTIVE_OTA_PUB_FILE="${COORD_PUB_FILE}"
fi
if [ -n "${EFFECTIVE_OTA_PUB_FILE}" ]; then
	rcn_append_flag --ota-pub-file "${EFFECTIVE_OTA_PUB_FILE}"
fi
if [ -n "${OTA_OS_VERSION_FILE:-}" ]; then
	rcn_append_flag --ota-os-version-file "${OTA_OS_VERSION_FILE}"
fi
if [ "${OTA_AUTO_APPLY:-false}" = "true" ]; then
	rcn_append_arg --ota-auto-apply
fi
if [ "${OTA_AUTO_REBOOT:-false}" = "true" ]; then
	rcn_append_arg --ota-auto-reboot
fi
if [ -n "${EXTRA_ARGS:-}" ]; then
	case "$-" in
		*f*) _rcn_noglob=1 ;;
		*) _rcn_noglob=0; set -f ;;
	esac
	# shellcheck disable=SC2086
	for _extra in ${EXTRA_ARGS}; do
		rcn_append_arg "${_extra}"
	done
	if [ "${_rcn_noglob}" -eq 0 ]; then
		set +f
	fi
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
	checkpath -d -o root:root -m 0700 "${DATA_PATH:-/data/rcn}"
	checkpath -d -m 0755 /var/log
	checkpath -f -m 0644 "${output_log}"
}
