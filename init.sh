#!/sbin/openrc-run
# shellcheck shell=ash
# shellcheck disable=SC2034

name="RCN Endpoint"
description="Retrocomp Network endpoint daemon and management UI"

command="/usr/bin/endpoint"
command_args="--data-path /data/user --listen :80 --wg-iface wg0 --lan-iface eth0"
command_background=true
pidfile="/run/${RC_SVCNAME}.pid"
output_log="/var/log/endpoint.log"
error_log="/var/log/endpoint.log"

depend() {
	use logger dns
	need net
	after firewall nftables wireguard
}

start_pre() {
	checkpath -d -m 0755 /var/log
	checkpath -f -m 0644 "${output_log}"
}
