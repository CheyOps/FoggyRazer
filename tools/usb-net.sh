#!/bin/bash
# Point the temporary PC-side connection "edge-usb" (172.16.42.2) at the Edge's current USB interface,
# on whichever PC port it is plugged in. The Edge only has one while a rescue, access or confirm boot image runs.
# A stuck PC port can leave a dead copy behind: use the newest one (highest interface number).
I=$(for n in /sys/class/net/*; do udevadm info -q property "$n" 2>/dev/null | grep -E '^ID_MODEL=(Zaviya_debug_shell|Razer_Edge_)' >/dev/null && echo "$(cat $n/ifindex) $(basename $n)"; done | sort -n | tail -1 | cut -d' ' -f2)
[ -n "$I" ] || { echo "no Edge USB network"; exit 1; }
nmcli -g connection.id con show edge-usb >/dev/null 2>&1 || nmcli con add type ethernet con-name edge-usb ifname "$I" save no \
  autoconnect yes ipv4.method manual ipv4.addresses 172.16.42.2/24 ipv4.never-default yes ipv6.method link-local >/dev/null
nmcli con mod edge-usb connection.interface-name "$I" --temporary 2>/dev/null || nmcli con mod --temporary edge-usb connection.interface-name "$I"
nmcli con up edge-usb >/dev/null && echo "$I up"
