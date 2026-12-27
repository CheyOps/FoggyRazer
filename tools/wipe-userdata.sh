#!/bin/bash
# Erase SteamOS and everything on it from the running "installer" system, so that Android formats its data partition
# again at the next start. Refuses unless the target is exactly the userdata partition. Usage: wipe-userdata.sh --yes
set -euo pipefail
cd "$(dirname "$0")/.."
[ "${1:-}" = --yes ] || { sed -n 2,3p "$0"; exit 1; }
E="python3 tools/edge-sh.py"
INFO=$($E 'd=/sys/class/block/sda11; grep -x PARTNAME=userdata $d/uevent; echo $(cat $d/start) $(blockdev --getsize64 /dev/sda11)' | tr '\n' ' ')
[ "$INFO" = "PARTNAME=userdata 42455360 99687936000 " ] || { echo "not the partition expected: $INFO"; exit 1; }
# the start and end are also written with zeros, then two places are read back: both must be empty
OUT=$($E 'set -e; blkdiscard /dev/sda11; dd if=/dev/zero of=/dev/sda11 bs=1M count=64 conv=fsync 2>/dev/null; dd if=/dev/zero of=/dev/sda11 bs=1M seek=95006 conv=fsync 2>/dev/null || true; sync
echo 3 > /proc/sys/vm/drop_caches; for s in 0 5000; do dd if=/dev/sda11 bs=1M skip=$s count=8 2>/dev/null | tr -d "\000" | wc -c; done' 180 | tr '\n' ' ')
[ "$OUT" = "0 0 " ] && echo "WIPED" || { echo "NOT wiped: $OUT"; exit 1; }
