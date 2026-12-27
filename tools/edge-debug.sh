#!/bin/bash
# Remote debug app on the Edge, from the PC:
#   edge-debug.sh install     put it on the Edge and turn it on (over USB, or Wi-Fi if it is on already)
#   edge-debug.sh uninstall | on | off | status | logs [lines]
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-}" = install ]; then
	PC=$(ip -4 route get 1.1.1.1 | grep -o 'src [0-9.]*' | cut -d' ' -f2)     # the PC's address on the home network
	[ -f device/debug_key ] || ssh-keygen -q -t ed25519 -N "" -C edge-debug -f device/debug_key
	T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
	cp -a debug-app/root/. "$T/"
	sed -i "s/@ALLOW@/root@$PC root@172.16.42.2/" "$T/usr/lib/edge-debug/sshd_config"
	printf 'restrict,pty,from="%s,172.16.42.2" %s\n' "$PC" "$(cat device/debug_key.pub)" > "$T/usr/lib/edge-debug/authorized_keys"
	chmod 755 "$T"/usr/bin/edge-debug "$T"/usr/lib/edge-debug/daemon; chmod 644 "$T"/usr/lib/edge-debug/{sshd_config,authorized_keys}
	tar -C "$T" -cf - usr/lib/edge-debug usr/bin/edge-debug usr/lib/systemd/system/edge-debug.service |
		tools/ssh-edge.sh 'tar -C / --no-same-owner --no-same-permissions --no-overwrite-dir -xpmf - && chmod 755 /usr/lib/edge-debug &&
			{ [ -s /usr/lib/edge-debug/host_key ] || ssh-keygen -q -t ed25519 -N "" -f /usr/lib/edge-debug/host_key; } &&
			systemctl daemon-reload && edge-debug on && systemctl restart edge-debug'
	ip=$(tools/ssh-edge.sh "ip -br -4 addr show wlan0" | grep -oE '[0-9]+(\.[0-9]+){3}' | head -1)
	echo "$ip" > device/wifi_ip
	echo "edge-debug $(tools/ssh-edge.sh 'cat /usr/lib/edge-debug/host_key.pub' | cut -d' ' -f1,2)" > device/debug_known_hosts
	echo "installed; the Edge is at $ip, only $PC may connect"
else
	tools/ssh-edge.sh "edge-debug ${*:-status}"
fi
