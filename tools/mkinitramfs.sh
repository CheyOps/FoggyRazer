#!/bin/bash
# Pack the mini initramfs: mkinitramfs.sh OUT
cd "$(dirname "$0")/.."
docker run --rm --network none -v "$PWD:/p" -w /p edge-tools bash -ec '
S=$(mktemp -d); mkdir -p $S/{bin,sbin,usr/bin,usr/sbin,proc,sys,dev,tmp,newroot,mnt,etc,root,run}
install -m755 downloads/busybox/x/usr/bin/busybox $S/bin/busybox; install -m755 src/initramfs/init $S/init
aarch64-linux-gnu-gcc -static -Os -s -o $S/bin/reboot-mode src/initramfs/reboot-mode.c
mknod -m600 $S/dev/console c 5 1; mknod -m666 $S/dev/null c 1 3
(cd $S && find . -print0 | LC_ALL=C sort -z | cpio --null -o -H newc --quiet) | gzip -9 > '"$1"'; chown '$(id -u):$(id -g)' '"$1"
