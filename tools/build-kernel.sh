#!/bin/bash
# Build the Edge SteamOS kernel (runs inside the edge-build container).
set -euo pipefail
SRC=/work/src/linux-v7.3-rc6; B=/work/build/steamos; O=/work/out/steamos
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION=+   # same version name however the source was fetched
mkdir -p $B
make -s -C $SRC O=$B defconfig
$SRC/scripts/kconfig/merge_config.sh -m -O $B $B/.config /proj/config/steamos-edge.config >/dev/null
make -s -C $SRC O=$B olddefconfig
echo "== options that did not stick"
while read -r l; do case "$l" in CONFIG_*) grep -qxF "$l" $B/.config || echo "  $l -> $(grep -E "^(# )?${l%%=*}[= ]" $B/.config || echo absent)";; "# CONFIG_"*) s=${l#\# }; s=${s%% *}; grep -q "^$s=" $B/.config && echo "  still set: $s";; esac; done < /proj/config/steamos-edge.config || true
make -C $SRC O=$B -j"${JOBS:-10}" Image.gz qcom/sm8350-razer-nicole.dtb modules
KREL=$(make -s -C $SRC O=$B kernelrelease); rm -rf $O; mkdir -p $O
cp $B/arch/arm64/boot/{Image,Image.gz} $B/arch/arm64/boot/dts/qcom/sm8350-razer-nicole.dtb $B/.config $B/System.map $O/
make -s -C $SRC O=$B modules_install INSTALL_MOD_PATH=$O/modroot INSTALL_MOD_STRIP=1
rm -f $O/modroot/lib/modules/$KREL/{build,source}
echo "$KREL" > $O/kernelrelease; ls -l $O; echo BUILD-DONE $KREL
