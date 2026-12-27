#!/bin/bash
# In a privileged container: add kernel modules, firmware, overlay/ and build/overlay/ to userdata.raw.
# Only adds or overwrites files inside the image; it deletes nothing.
set -euo pipefail
IMG=/p/build/image/userdata.raw
K=/p/build/work/out/steamos
KREL=$(cat "$K/kernelrelease")
R=/t
mkdir -p "$R"
mount -o loop "$IMG" "$R"
trap 'umount -R /t 2>/dev/null || true' EXIT

mkdir -p "$R/usr/lib/modules"
rsync -a --chown=0:0 "$K/modroot/lib/modules/$KREL" "$R/usr/lib/modules/"
rsync -rl --chown=0:0 --chmod=D755,F644 /p/build/fwroot/ "$R/"
for o in overlay build/overlay; do rsync -rlp --chown=0:0 --chmod=Dgo+rx,go-w --exclude=__pycache__ /p/$o/ "$R/"; done
chmod 755 "$R/usr/lib/edge/guard" "$R/usr/lib/edge/usb-role"

# The System Settings page is built by the image's own compiler, run through qemu (qemu-user-static with binfmt on the PC)
mount --bind /dev "$R/dev"; chroot "$R" /usr/bin/bash /usr/lib/edge/settings-page/build ||
	echo "WARNING: the System Settings page was not built; tools/deploy-edge.sh builds it on the Edge"
# Camera support, if SteamOS's packages are in downloads/ (else tools/deploy-edge.sh gets them on the Edge)
if ls /p/downloads/camera-packages/*.pkg.tar.zst > /dev/null 2>&1 && (cd /p/downloads/camera-packages && sha256sum --quiet -c /p/config/camera-packages.sha256); then
	mkdir "$R/edge-pkg"; cp /p/downloads/camera-packages/*.pkg.tar.zst "$R/edge-pkg/"; mount -t proc proc "$R/proc"
	sed '/^CheckSpace/d' "$R/etc/pacman.conf" > "$R/edge-pkg/pacman.conf"
	chroot "$R" /usr/bin/bash -c 'pacman --config /edge-pkg/pacman.conf -U --needed --noconfirm /edge-pkg/*.pkg.tar.zst' ||
		echo "WARNING: camera packages not installed; tools/deploy-edge.sh installs them on the Edge"
	umount "$R/proc"; rm -rf "$R/edge-pkg"
fi
umount "$R/dev"

W="$R/usr/lib/systemd/system"
mkdir -p "$W/multi-user.target.wants" "$W/sysinit.target.wants" "$W/sockets.target.wants"
ln -sfn ../nicole-fan.service "$W/multi-user.target.wants/nicole-fan.service"
ln -sfn ../edge-menu-buttons.service "$W/multi-user.target.wants/edge-menu-buttons.service"
ln -sfn ../edge-guard.service "$W/sysinit.target.wants/edge-guard.service"

# One ext4 on userdata: root + home, grows on first boot.
printf '%s\n' '# Razer Edge: one ext4 on the internal userdata partition, /home included.' \
  'PARTLABEL=userdata / ext4 defaults,noatime,commit=30,x-systemd.growfs 0 1' > "$R/etc/fstab"
U="$R/var/lib/overlays/etc/upper"
mkdir -p "$U"
cp -a "$R/etc/fstab" "$U/fstab"
truncate -s0 "$R/etc/machine-id"
if [ -f "$U/machine-id" ]; then truncate -s0 "$U/machine-id"; fi

# Never repartition the internal disk.
python3 - "$R/usr/lib/steamos/steamos-sm8550-expand-home" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
if "Razer Edge" not in s:
    i = s.index("\n", s.index("#!")) + 1
    s = (s[:i] + "# Razer Edge: internal disk, root grows by itself. Never repartition.\n"
         'if grep -qa "Razer Edge" /sys/firmware/devicetree/base/model 2>/dev/null; then '
         'echo "Razer Edge: skip"; exit 0; fi\n' + s[i:])
    open(p, "w").write(s)
PY
echo "$KREL $(date -Iseconds)" > "$R/usr/lib/edge/build"

echo "== findings"
ls "$R/usr/lib/firmware/qca" 2>/dev/null | grep -i wcn | head || true
ls "$R/usr/bin/sshd" "$R/usr/share/vulkan/icd.d" || true
sync
df -m "$R" | tail -1
umount /t
e2fsck -fp "$IMG" || [ $? -le 1 ]
echo APPLY-DONE
