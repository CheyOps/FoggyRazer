#!/bin/bash
# Fetch and make everything the build needs that is not in this project:
#   prepare.sh all | device|containers|downloads|sources|firmware|dtbo|ramdisks|input32|focus|kernel
# Works on the PC only and never touches the Edge. Steps that are already done are skipped or simply done again.
set -euo pipefail
cd "$(dirname "$0")/.."
B=build; I=downloads/stock-ota/images; ME="$(id -u):$(id -g)"
ZAVIYA=93cdeab9d79d6fb1b0df08f86df8b9dcf08715e9; NICOLE=cf9b2ca55403c7f6bae90294e6525f987c429dba
box() { docker run --rm --network none -u "$ME" -v "$PWD:/p" -w /p "$@"; }
device() {     # what belongs to your own Edge only
	local f ok=1
	for f in wifi-address bluetooth-address; do
		grep -qiE '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' device/$f 2>/dev/null || { echo "device/$f is missing or not like aa:bb:cc:dd:ee:ff"; ok=0; }
	done
	grep -qE '^fastboot [^ ]+$' device/serials 2>/dev/null || { echo "device/serials is missing or has no line like: fastboot SERIAL"; ok=0; }
	[ $ok = 1 ] || { echo "README.md, step 2, says where to find them"; return 1; }
	# the Wi-Fi driver only knows a generic address
	local D=$B/overlay/usr/lib/systemd/network; mkdir -p $D
	printf '%s\n' '[Match]' 'Driver=ath11k_pci' '' '[Link]' 'NamePolicy=keep kernel' "MACAddress=$(tr -d '[:space:]' < device/wifi-address)" > $D/10-edge-wifi.link
}
containers() { docker build -t edge-build --target build docker; docker build -t edge-tools --target tools docker; }
get() {        # get URL FILE SHA256: download, continuing where it stopped, and check once
	[ ! -f "$2.ok" ] || return 0
	mkdir -p "$(dirname "$2")"
	echo "$3  $2" | sha256sum --quiet -c - > /dev/null 2>&1 || { echo "downloading $2"; curl -fL --retry 5 -C - -o "$2" "$1"; echo "$3  $2" | sha256sum --quiet -c -; }
	touch "$2.ok"
}
downloads() {  # from their makers' own servers
	local D=downloads
	get https://downloads.zaviyaos.workers.dev/1.5/zaviya-sm8550-1.5.0.img.zst $D/zaviya/zaviya-sm8550-1.5.0.img.zst \
		4a57feb6ebf76f83b4943549f3073765315812719ba4803f01ee0cf64b9515fc
	get https://android.googleapis.com/packages/ota-api/package/07926a5297a8b020424230d5486ef452f666647f.zip $D/stock-ota/ota.zip \
		b442f2e3cd838c6a8c553c3c273dcca743975edfb0d7bc98c2ff69d859ed1c54
	get https://github.com/ssut/payload-dumper-go/releases/download/2.1.0/payload-dumper-go_2.1.0_linux_amd64.tar.gz $D/payload-dumper-go/pdg.tgz \
		bbbb53a71955c69272afdef7bc7e83a1bb1770f453d0c21dcaf61a3ba0463c11
	[ -f $D/zaviya/zaviya.img ] || { zstd -d $D/zaviya/zaviya-sm8550-1.5.0.img.zst -o $D/zaviya/zaviya.img.part; mv $D/zaviya/zaviya.img.part $D/zaviya/zaviya.img; }
	if ! (cd $I 2>/dev/null && sha256sum --quiet -c ../../../config/stock-images.sha256 2>/dev/null); then
		tar -C $D/payload-dumper-go -xzf $D/payload-dumper-go/pdg.tgz payload-dumper-go; mkdir -p $I
		box edge-tools bash -ec "T=\$(mktemp -d); unzip -q -d \$T $D/stock-ota/ota.zip payload.bin; $D/payload-dumper-go/payload-dumper-go -o $I \$T/payload.bin"
		(cd $I && sha256sum --quiet -c ../../../config/stock-images.sha256)
	fi
}
sources() {
	local S=downloads/src L=build/work/src/linux-v7.3-rc6 p c
	[ -d $S/zaviya ] || { git clone https://github.com/hashtagbasit/Zaviya.git $S/zaviya; git -C $S/zaviya checkout -q $ZAVIYA; }
	[ -d $S/nicole-linux ] || { git clone https://github.com/aktundoruk/nicole-linux.git $S/nicole-linux; git -C $S/nicole-linux checkout -q $NICOLE; }
	if [ ! -d $L ]; then
		mkdir -p build/work/src; git clone --depth 1 -b v7.3-rc6 https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git $L.part
		for p in patches/000*.patch; do git -C $L.part apply "$PWD/$p"; done; mv $L.part $L
	fi
	if [ ! -f downloads/busybox/x/usr/bin/busybox ]; then
		mkdir -p downloads/busybox/x/usr/bin; c=$(docker create --platform linux/arm64 busybox:1.37-musl)
		docker cp "$c:/bin/busybox" downloads/busybox/x/usr/bin/busybox; docker rm "$c" >/dev/null
	fi
}
firmware() {   # Razer's and Qualcomm's firmware may not be shared, so it comes out of your own copy
	local F; F=$(mktemp -d "$B/fw.XXXX"); mkdir -p "$F/modem" "$F/vendor"
	box edge-tools bash -ec "mcopy -s -n -i downloads/stock-ota/images/modem.img ::/image $F/modem/; debugfs -R 'rdump /firmware $F/vendor' downloads/stock-ota/images/vendor.img 2>/dev/null"
	python3 -B - "$F" "$B/fwroot/usr/lib/firmware" <<'PY'
import os, shutil, sys
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("fw", "downloads/src/nicole-linux/pmaports/device-razer-nicole/nicole-firmware-cek").load_module()
img, v, o = sys.argv[1] + "/modem/image/", sys.argv[1] + "/vendor/firmware/", sys.argv[2] + "/"
q, w = o + "qcom/sm8350/razer/nicole/", o + "ath11k/WCN6855/hw1.1/"
for d in (q, w, o + "qca"): os.makedirs(d, exist_ok=True)
for f in ("adsp", "slpi", "cdsp"): m.mdt_merge(img + f + ".mdt", q + f + ".mbn"); m.check_elf(q + f + ".mbn")
for s, d in (("amss.bin",) * 2, ("m3.bin",) * 2, ("regdb.bin",) * 2, ("bdwlan.elf", "board.bin")): shutil.copy(img + s, w + d)
for s, d in (("a660_zap.elf", "a660_zap.mbn"), ("vpu20_4v.mbn",) * 2, ("aw882xx_acf.bin", "aw88261_acf.bin")): shutil.copy(v + s, q + d)
for s in ("a660_sqe.fw", "a660_gmu.bin"): shutil.copy(v + s, o + "qcom/" + s)
shutil.copy(v + "aw8622x_haptic.bin", o)
PY
	rm -rf "$F"
	for f in wcnhpbtfw10.tlv wcnhpnv10.bin; do curl -fsSL -o "$B/fwroot/usr/lib/firmware/qca/$f" "https://gitlab.com/kernel-firmware/linux-firmware/-/raw/main/qca/$f"; done
}
dtbo() {       # the bootloader wants Razer's table around our (almost empty) overlay
	mkdir -p "$B/dtbo/entries"; local T=downloads/src/nicole-linux/scripts/build/dtbo-araci.py
	box edge-tools bash -ec "python3 $T ayikla downloads/stock-ota/images/dtbo.img $B/dtbo/entries >/dev/null
python3 -B -c \"
import importlib.util as u
s=u.spec_from_file_location('d','$T'); m=u.module_from_spec(s); s.loader.exec_module(m)
m.write_table('$B/dtbo/nicole-only.img', open('$B/dtbo/entries/entry-23.dtbo','rb').read())\"
python3 $T parca $B/dtbo/nicole-only.img $B/dtbo/k-hic.img ''"
}
ramdisks() {
	mkdir -p "$B/initramfs"; tools/mkinitramfs.sh "$B/initramfs/mini.cpio.gz"
	docker run --rm --network none -v "$PWD:/p" -w /p edge-tools bash -ec 'S=$(mktemp -d); mkdir -p $S/bin $S/dev $S/proc $S/sys
install -m755 downloads/busybox/x/usr/bin/busybox $S/bin/
for f in init konkr-update-recover bootdebug; do install -m755 downloads/src/zaviya/external-and-mods/kernel-common/initramfs/$f $S/; done
mknod -m600 $S/dev/console c 5 1; (cd $S && find . | LC_ALL=C sort | cpio -o -H newc --quiet) | gzip -9 > '"$B/initramfs/steamos.cpio.gz; chown $ME $B/initramfs/steamos.cpio.gz"
}
input32() {    # controllers in old 32-bit games; needs a gcc that knows -m32
	local D=$B/overlay/usr/lib/edge/i386; mkdir -p $D
	gcc -m32 -O2 -shared -fPIC -nostdlib -fno-stack-protector -s -o $D/libedge-input32.so src/input32/input32.c
}
focus() {      # System Settings without the on-screen keyboard at start
	local D=$B/overlay/usr/lib/edge/arm64; mkdir -p $D
	box edge-build aarch64-linux-gnu-gcc -Wall -O2 -shared -fPIC -s -o $D/libedge-settings-focus.so src/settings-focus/settings-focus.c
}
kernel() { docker run --rm --network none -u "$ME" -v "$PWD/build/work:/work" -v "$PWD:/proj:ro" edge-build /proj/tools/build-kernel.sh; }
case "${1:-}" in
	device|containers|downloads|sources|firmware|dtbo|ramdisks|input32|focus|kernel) "$1" ;;
	all) for s in device containers downloads sources firmware dtbo ramdisks input32 focus kernel; do echo "== $s"; $s; done ;;
	*) sed -n 2,4p "$0"; exit 1 ;;
esac
