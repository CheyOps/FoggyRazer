#!/bin/bash
# Write the SteamOS image to the Edge's userdata from the running "installer" system,
# over the USB network, then read it back and compare hashes.
# Refuses unless the target is exactly the userdata partition and the write guard is active.
set -euo pipefail
cd "$(dirname "$0")/.."
E="python3 tools/edge-sh.py"
SIZE=$(stat -c%s build/image/userdata.raw)
WANT=$(cut -d' ' -f1 build/image/userdata.raw.sha256)

DEV=$($E 'for u in /sys/class/block/sd*/uevent; do grep -qx PARTNAME=userdata $u && d=${u%/uevent} && echo ${d##*/}; done; true' | tr -d '[:space:]')
INFO=$($E "echo \$(cat /sys/class/block/$DEV/start) \$(blockdev --getsize64 /dev/$DEV) \$(cat /sys/module/ufshcd_core/parameters/write_ranges)" | tr -d '\n')
echo "target: $DEV | $INFO"
[ "$DEV" = sda11 ] || { echo "unexpected device name"; exit 1; }
[ "$INFO" = "42455360 99687936000 0:5306920:24337875,4:304631:24576,4:329275:6144,4:403880:24576" ] || { echo "partition or write guard not as expected"; exit 1; }

send_piece() {
  local want=$(( SIZE - ($1 << 30) )); [ $want -le $((1 << 30)) ] || want=$((1 << 30))
  $E "rm -f /tmp/w.*; (nc -l -p 9000 | gunzip -c | dd of=/dev/$DEV bs=1M seek=$(($1 * 1024)) conv=notrunc 2>/tmp/w.log; echo done > /tmp/w.done) >/dev/null 2>&1 & echo listening" > /dev/null || return 1
  sleep 1
  dd if=build/image/userdata.raw bs=1M skip=$(($1 * 1024)) count=1024 status=none | gzip -1 | python3 -c '
import socket, sys
s = socket.create_connection(("172.16.42.1", 9000), timeout=20)
while b := sys.stdin.buffer.read(1 << 20): s.sendall(b)
s.shutdown(socket.SHUT_WR)' 2>/dev/null || return 1
  for _ in $(seq 30); do
    if $E 'cat /tmp/w.done 2>/dev/null; true' 2>/dev/null | grep -q done; then
      $E 'cat /tmp/w.log' | grep -q "^$want bytes" && return 0 || return 1
    fi
    sleep 1
  done
  return 1
}

case "${1:-all}" in
  all|write)
    # In 1 GiB pieces, each compressed on the way. The USB network can stall after a few GB (seen once, at 4.0 GB):
    # then the link is restarted over the USB serial line and the piece is sent again.
    $E 'killall nc 2>/dev/null; sleep 1; true'
    PIECES=$(( (SIZE + (1 << 30) - 1) >> 30 ))
    for ((i = 0; i < PIECES; i++)); do
      for try in 1 2 3 4; do
        if send_piece $i; then echo "piece $((i + 1))/$PIECES written"; break; fi
        [ $try -lt 4 ] || { echo "piece $((i + 1)) failed four times"; exit 1; }
        echo "piece $((i + 1)) stalled: restarting the USB network and sending it again"
        python3 tools/acm.py 'killall nc; ifconfig usb0 down; sleep 1; ifconfig usb0 172.16.42.1 netmask 255.255.255.0 up' 10 > /dev/null || true
        sleep 5
      done
    done
    $E sync 60
    $E 'cat /tmp/thermal'
    ;;&
  all|verify)
    $E "echo 3 > /proc/sys/vm/drop_caches; (dd if=/dev/$DEV bs=1M count=$((SIZE / 1048576)) 2>/dev/null | sha256sum > /tmp/v.sum; echo done > /tmp/v.done) & echo verifying"
    for _ in $(seq 1 300); do $E 'cat /tmp/v.done 2>/dev/null; true' | grep -q done && break; sleep 2; done
    GOT=$($E 'cut -d" " -f1 /tmp/v.sum' | tr -d '[:space:]')
    echo "want $WANT"
    echo "got  $GOT"
    [ "$GOT" = "$WANT" ] && echo VERIFIED || { echo MISMATCH; exit 1; }
    ;;
esac
