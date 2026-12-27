#!/bin/bash
# Read-only raw backup of the Edge into backup/raw/, each part read twice and compared. The Edge runs a rooted Android
# that was only started, not installed: RECOVERY.md, "Raw backup". Private: it holds your Edge's calibration and serial numbers.
# Parts: name, disk, first block, number of blocks (4096 bytes each; 0 = the whole disk). They fit the Edge WiFi, build 172.
cd "$(dirname "$0")/.." && mkdir -p backup/raw && cd backup/raw || exit 1
rc=0; : > SHA256SUMS.raw
while read -r n dev skip cnt <&3; do
  c=""; [ "$cnt" != 0 ] && c="count=$cnt"
  cmd="dd if=/dev/block/$dev bs=4096 skip=$skip $c 2>/dev/null"
  h=$(../../tools/su.sh "$cmd | sha256sum" 2>/dev/null | awk '{print $1}')
  l=$(../../tools/su.sh "$cmd" | tee >(zstd -q -T4 -3 -f -o "$n.img.zst") | sha256sum | awk '{print $1}')
  wait
  if [ -n "$h" ] && [ "$h" = "$l" ]; then s=OK; else s=MISMATCH; rc=1; fi
  echo "$s $n device=$h local=$l"; echo "$l  $n.img" >> SHA256SUMS.raw
done 3<<'LIST'
sda-head-gpt-persist-misc-frp sda 0 8712
super sda 8712 2097152
sda-vbmeta-metadata sda 2105864 4128
sda-tail-gpt sda 29644736 64
sdb sdb 0 0
sdc sdc 0 0
sdd sdd 0 0
sde sde 0 0
sdf sdf 0 0
LIST
exit $rc
