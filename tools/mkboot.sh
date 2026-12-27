#!/bin/bash
# Build boot/vendor_boot/dtbo images for one variant: mkboot.sh mini|installer|steamos|steamos-access|steamos-confirm|steamos-debug
# Only writes files under build/boot/. Never talks to the device.
set -euo pipefail
if [ "${IN_BOX:-}" != 1 ]; then
  cd "$(dirname "$0")/.."
  mkdir -p "build/boot/$1"
  exec docker run --rm --network none -u "$(id -u):$(id -g)" -e IN_BOX=1 -e MEM_SCALE="${MEM_SCALE:-full}" -v "$PWD:/p" -w /p edge-tools /p/tools/mkboot.sh "$1"
fi
V=$1
O=build/boot/$V
K=build/work/out/steamos
D=/tmp/edge.dtb
cp "$K/sm8350-razer-nicole.dtb" "$D"
fdtput -t u "$D" / qcom,msm-id 439 131073 502 131073
fdtput -t u "$D" / qcom,board-id 0 0
ufs=$(fdtget -l "$D" /soc@0 | grep -E '^ufshc@|^ufs@' | head -1)
phy=$(fdtget -l "$D" /soc@0 | grep -E '^phy@1d87000')
PANIC="panic=30 softlockup_panic=1 hung_task_panic=1 rcupdate.rcu_cpu_stall_panic=1"
COMMON="fw_devlink.sync_state=timeout swiotlb=2048 $PANIC"
if [ "$V" = mini ]; then
  RD=build/initramfs/mini.cpio.gz
  CMD="console=tty0 $COMMON video=DSI-1:panel_orientation=normal fbcon=rotate:1 fbcon=font:TER16x32 loglevel=8 ignore_loglevel clk_ignore_unused pd_ignore_unused nicole.oto_donus=240"
  echo "mini: internal storage is $(fdtget "$D" "/soc@0/$ufs" status)"
elif [ "$V" = installer ]; then
  # mini shell system that can write userdata and slot B boot images only (kernel write guard)
  RD=build/initramfs/mini.cpio.gz
  fdtput -t s "$D" "/soc@0/$ufs" status okay
  fdtput -t s "$D" "/soc@0/$phy" status okay
  CMD="console=tty0 $COMMON video=DSI-1:panel_orientation=normal fbcon=rotate:1 fbcon=font:TER16x32 loglevel=6 clk_ignore_unused pd_ignore_unused nicole.kabuk ufshcd_core.write_ranges=0:5306920:24337875,4:304631:24576,4:329275:6144,4:403880:24576"
else
  RD=build/initramfs/steamos.cpio.gz
  fdtput -t s "$D" "/soc@0/$ufs" status okay
  fdtput -t s "$D" "/soc@0/$phy" status okay
  # Writes allowed on userdata (LUN 0) and on boot_b, vendor_boot_b, dtbo_b (LUN 4) only.
  CMD="$COMMON video=DSI-1:panel_orientation=left_side_up irqaffinity=0-3 mem_sleep_default=s2idle rw rootwait root=PARTLABEL=userdata rootfstype=ext4 errors=remount-ro steamos.root=PARTLABEL=userdata ufshcd_core.write_ranges=0:5306920:24337875,4:304631:24576,4:329275:6144,4:403880:24576"
  if [ "$V" = steamos-debug ]; then
    CMD="console=tty0 loglevel=6 steamos.usbshell=1 $CMD"
  else
    CMD="quiet loglevel=0 systemd.show_status=0 vt.global_cursor_default=0 $CMD"
    # Temporary access for the PC (tools/dev-access.sh): a USB shell from the startup ramdisk. For
    # tools/confirm-slot.sh also open the four partition table blocks that hold boot_b's status.
    case "$V" in
      steamos-access) CMD="steamos.usbshell=1 $CMD" ;;
      steamos-confirm) CMD="steamos.usbshell=1 $CMD,4:1:1,4:3:1,4:1572860:1,4:1572863:1" ;;
    esac
  fi
fi
if [ "$V" != mini ] && [ "$V" != installer ]; then
  # This Edge's own Bluetooth address, least significant byte first, from device/bluetooth-address (aa:bb:cc:dd:ee:ff).
  BA=$(tr -d '[:space:]' < device/bluetooth-address | tr A-F a-f || true)
  [[ $BA =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]] || { echo 'device/bluetooth-address is missing or not like aa:bb:cc:dd:ee:ff'; exit 1; }
  BT=$(for q in $(fdtget -l "$D" /soc@0 | grep '^geniqup@'); do for n in $(fdtget -l "$D" "/soc@0/$q" | grep '^serial@'); do
    fdtget -l "$D" "/soc@0/$q/$n" | grep -qx bluetooth && echo "/soc@0/$q/$n/bluetooth"; done; done; true)
  [ "$(echo "$BT" | wc -w)" = 1 ]
  fdtput -t bx "$D" "$BT" local-bd-address $(tr ':' '\n' <<< "$BA" | tac)
  echo "bluetooth: $BT $(fdtget -t bx "$D" "$BT" local-bd-address)"
fi
if [ "$V" != mini ] && [ "$V" != installer ]; then
  # Core sizes and power weights from Razer's stock DTB (LahainaP v2.1). Without them the scheduler
  # treats all eight cores as equal. These are scheduling hints; they change no voltage or clock.
  for c in 0:1024:100 100:1024:100 200:1024:100 300:1024:100 400:1946:499 500:1946:499 600:1946:499 700:2048:760; do
    IFS=: read -r n cap dpc <<< "$c"
    fdtget "$D" "/cpus/cpu@$n" compatible > /dev/null
    fdtput -t u "$D" "/cpus/cpu@$n" capacity-dmips-mhz "$cap"
    fdtput -t u "$D" "/cpus/cpu@$n" dynamic-power-coefficient "$dpc"
  done
  # Slow down earlier (stock 90/95 C CPU, 85 C GPU) and check every 100 ms (stock 250).
  for z in $(fdtget -l "$D" /thermal-zones | grep -E '^(cpu|gpu)'); do
    t=80000; [ "${z#gpu}" = "$z" ] || t=82000
    fdtput -t u "$D" "/thermal-zones/$z/trips/trip-point0" temperature "$t"
    [ "${z#cpu}" = "$z" ] || fdtput -t u "$D" "/thermal-zones/$z/trips/trip-point1" temperature 87000
    fdtput -t u "$D" "/thermal-zones/$z" polling-delay-passive 100
  done
  # Memory and L3 clocks follow the load (tools/mem-scale.py). MEM_SCALE=monitors|off for testing.
  if [ "${MEM_SCALE:-full}" != off ]; then
    python3 tools/mem-scale.py "$D" /tmp/ms.dtb "${MEM_SCALE:-full}"; mv /tmp/ms.dtb "$D"
  fi
fi
: | cpio -o -H newc --quiet | gzip -9 > /tmp/empty.gz
mkbootimg --header_version 3 --kernel "$K/Image.gz" --ramdisk "$RD" --cmdline "$CMD" \
  --os_version 12.0.0 --os_patch_level 2025-01 -o "$O/boot.img"
mkbootimg --header_version 3 --vendor_boot "$O/vendor_boot.img" --dtb "$D" \
  --vendor_ramdisk /tmp/empty.gz --vendor_cmdline "" --base 0 --pagesize 4096 \
  --kernel_offset 0x8000 --ramdisk_offset 0x1000000 --tags_offset 0x100 --dtb_offset 0x1f00000
python3 downloads/src/nicole-linux/scripts/build/dtbo-araci.py kok build/dtbo/k-hic.img "$O/dtbo.img" \
  "compatible=$(fdtget -t s "$D" / compatible | tr ' ' '|')"
cp "$D" "$O/edge.dtb"
echo "$CMD" > "$O/cmdline"
ls -l "$O"
