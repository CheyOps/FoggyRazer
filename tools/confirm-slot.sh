#!/bin/bash
# Mark slot B as a confirmed boot, once, after a fresh install. Without this the bootloader counts down
# seven starts and then goes back to Android. The Edge is in fastboot mode, with SteamOS and its boot images installed.
# Starts SteamOS once with an image that is not written to the Edge: it gives temporary access over USB and may also
# write the four partition table blocks holding slot B's status. Those are saved and compared before and after.
set -euo pipefail
cd "$(dirname "$0")/.."
SSH="tools/ssh-edge.sh"; export EDGE_VIA=usb
NS=downloads/src/nicole-linux/pmaports/device-razer-nicole/nicole-slot; [ -f "$NS" ]
OPEN="0:5306920:24337875,4:304631:24576,4:329275:6144,4:403880:24576,4:1:1,4:3:1,4:1572860:1,4:1572863:1"
GOOD='^boot_b .*active 1 .*ok 1 unbootable 0'
table() { $SSH "dd if=/dev/sde bs=4096 count=16 2>/dev/null; dd if=/dev/sde bs=4096 skip=1572848 count=16 2>/dev/null" > "$1"; [ "$(stat -c%s "$1")" = 131072 ]; }

tools/dev-access.sh ${1:-steamos-confirm}
if $SSH python3 - < tools/slots.py | grep "$GOOD" > /dev/null; then
  echo "slot B is already confirmed"
else
  [ "$($SSH cat /sys/module/ufshcd_core/parameters/write_ranges)" = "$OPEN" ] || { echo "the partition table is not open for writing; nothing changed"; exit 1; }
  D=build/slot-confirm-$(date +%Y%m%d-%H%M%S); mkdir -p "$D"
  table "$D/before.bin"
  $SSH 'cat > /run/nicole-slot' < "$NS"
  $SSH 'cat > /run/confirm.py' < tools/confirm-slot-b.py
  $SSH python3 /run/confirm.py /run/nicole-slot /dev/sde --write || echo "the change was refused"
  $SSH 'sync; echo 3 > /proc/sys/vm/drop_caches'
  table "$D/after.bin"
  echo "partition table bytes changed: $(cmp -l "$D/before.bin" "$D/after.bin" | wc -l) (about 18 is right); copies in $D"
  $SSH python3 - < tools/slots.py | tee "$D/slots.txt"
  grep -q "$GOOD" "$D/slots.txt" || { echo "slot B NOT confirmed"; $SSH systemctl reboot || true; exit 1; }
  echo "slot B confirmed"
fi
echo "restarting the Edge with its own boot image: that ends the access"
$SSH systemctl reboot || true
