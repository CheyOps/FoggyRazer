#!/bin/bash
# Run a command on the Edge: ssh-edge.sh 'command'. Uses the USB cable, or Wi-Fi if the cable does not
# answer and the remote debug app (tools/edge-debug.sh) is on. EDGE_VIA=usb|wifi forces one of them.
B=$(cd "$(dirname "$0")/../device" && pwd); O=(-o ConnectTimeout=5 -o BatchMode=yes)
via=${EDGE_VIA:-}; ip=$(cat "$B/wifi_ip" 2>/dev/null)
if [ -z "$via" ]; then
	if timeout 2 bash -c 'exec 3<>/dev/tcp/172.16.42.1/22' 2>/dev/null || [ -z "$ip" ]; then via=usb; else via=wifi; fi
fi
if [ "$via" = wifi ]; then
	exec ssh -i "$B/debug_key" -p 2222 "${O[@]}" -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o HostKeyAlias=edge-debug \
		-o UserKnownHostsFile="$B/debug_known_hosts" "root@$ip" "$@"
fi
exec ssh -i "$B/key" "${O[@]}" -o StrictHostKeyChecking=no -o UserKnownHostsFile="$B/known_hosts" root@172.16.42.1 "$@"
