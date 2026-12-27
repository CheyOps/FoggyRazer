#!/bin/bash
# In a privileged container: merge the Zaviya root + home partitions into one ext4 image.
set -euo pipefail
mkdir -p /p/build/image
IMG=/p/build/image/userdata.raw; Z=/p/downloads/zaviya/zaviya.img
mkdir -p /r /h /t; trap 'umount /t /h /r 2>/dev/null || true' EXIT
mount -o ro,noload,loop,offset=$((1050624*512)),sizelimit=$((29472768*512)) $Z /r
mount -o ro,noload,loop,offset=$((30523392*512)),sizelimit=$((7176192*512)) $Z /h
rm -f $IMG; truncate -s 17G $IMG; mkfs.ext4 -q -F -b 4096 -L steamos -m 1 $IMG
mount -o loop $IMG /t
rsync -aHAX --numeric-ids /r/ /t/ --exclude=/lost+found --exclude='/usr/lib/modules/*'
rsync -aHAX --numeric-ids /h/ /t/home/ --exclude=/lost+found
sync; df -m /t | tail -1; umount /t; e2fsck -fn $IMG | tail -2; echo BASE-DONE
