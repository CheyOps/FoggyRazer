#!/bin/bash
# Temporary root access to a running SteamOS over the USB cable, for the other tools (ssh-edge.sh, flash-b.sh, deploy-edge.sh).
# Nothing of it is installed on the Edge: the bootloader starts a boot image once without writing it, that image opens
# a shell on the USB serial line, and the login made through it lives in memory. A restart ends it.
#   dev-access.sh [IMAGE]   the Edge is in fastboot mode (power off, hold Volume Down, plug in USB). IMAGE: steamos-access
set -euo pipefail
cd "$(dirname "$0")/.."
IMG=${1:-steamos-access}
[ -f device/key ] || ssh-keygen -q -t ed25519 -N "" -C edge -f device/key
if [ "$IMG" != connect ]; then        # "connect": it already runs one
  S=$(awk '/fastboot/{print $2}' device/serials)
  fastboot devices | grep "^$S" > /dev/null || { echo "the Edge is not in fastboot mode"; exit 1; }
  tools/mkboot.sh "$IMG" > /dev/null
  fastboot -s "$S" boot "build/boot/$IMG/boot.img"
fi
echo "waiting for the Edge"
port() { for t in /dev/ttyACM*; do udevadm info -q property -n "$t" 2>/dev/null | grep -x ID_MODEL=Zaviya_debug_shell > /dev/null && return 0; done; return 1; }
up=0
for _ in $(seq 45); do
  sleep 3; port || continue
  # a shell from before the system took over sees nothing of it: end it, the next one does
  if timeout 20 python3 tools/acm.py 'systemctl is-active multi-user.target' 5 2>/dev/null | grep -x active > /dev/null; then up=1; break; fi
  timeout 20 python3 tools/acm.py exit 1 > /dev/null 2>&1 || true
done
[ $up = 1 ] || { echo "no shell on the USB serial line"; exit 1; }
python3 tools/acm.py "mkdir -p -m 700 /run/edge-dev; cd /run/edge-dev; echo '$(cat device/key.pub)' > authorized_keys; [ -f host_key ] || ssh-keygen -q -t ed25519 -N '' -f host_key; ip addr replace 172.16.42.1/24 dev usb0; ip link set usb0 up; printf '%s\n' 'ListenAddress 172.16.42.1' 'HostKey /run/edge-dev/host_key' 'AuthorizedKeysFile /run/edge-dev/authorized_keys' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'UsePAM yes' 'PidFile none' > sshd_config; systemctl is-active -q edge-dev || systemd-run -q --unit=edge-dev /usr/bin/sshd -D -f /run/edge-dev/sshd_config; cd /" 15 > /dev/null
rm -f device/known_hosts          # the Edge makes a new key every time
for _ in $(seq 10); do
  ping -c1 -W1 172.16.42.1 > /dev/null 2>&1 || tools/usb-net.sh > /dev/null 2>&1 || true
  sleep 2; EDGE_VIA=usb tools/ssh-edge.sh true 2>/dev/null && { echo "connected, until the Edge restarts"; exit 0; }
done
echo "the shell works but the login does not"; exit 1
