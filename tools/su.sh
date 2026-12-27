#!/bin/bash
# Run a command on the Edge as root (RAM-booted Android only). Usage: su.sh 'cmd'
exec adb -s "$(sed -n 's/^adb //p' "$(dirname "$0")/../device/serials")" exec-out "/debug_ramdisk/su -c $(printf %q "$1")"
