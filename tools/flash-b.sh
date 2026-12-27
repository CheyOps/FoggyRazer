#!/bin/bash
# Write build/boot/VARIANT to slot B from the running SteamOS over SSH, with read-back check.
# Usage: flash-b.sh VARIANT. The kernel write guard blocks every other boot partition.
set -euo pipefail
cd "$(dirname "$0")/.."
S="ssh -i device/key -o StrictHostKeyChecking=no -o UserKnownHostsFile=device/known_hosts -o ConnectTimeout=5 -o BatchMode=yes root@172.16.42.1"
for p in dtbo vendor_boot boot; do
  f=build/boot/$1/$p.img; n=$(stat -c%s "$f"); [ $((n % 4096)) = 0 ] || truncate -s %4096 "$f"; n=$(stat -c%s "$f")
  want=$(sha256sum < "$f")
  got=$($S "set -e; d=\$(readlink -f /dev/disk/by-partlabel/${p}_b); [ -b \$d ]; dd of=\$d bs=1M conv=fsync 2>/dev/null; echo 3 > /proc/sys/vm/drop_caches; head -c $n \$d | sha256sum" < "$f")
  [ "$want" = "$got" ] && echo "${p}_b written and verified" || { echo "${p}_b MISMATCH"; exit 1; }
done
