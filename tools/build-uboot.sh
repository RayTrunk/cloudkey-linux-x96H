#!/bin/bash
# Build TF-A (BL31 for the H616/H618) and mainline U-Boot for the X96H.
# Result: OUT_DIR/u-boot-sunxi-with-spl.bin, to be written at 8 KiB of the SD card.
# Usage: tools/build-uboot.sh UBOOT_TREE TFA_TREE PYTHON_VENV OUT_DIR
set -euo pipefail
[ $# -eq 4 ] || { sed -n 2,4p "$0"; exit 1; }
UB=$(realpath "$1"); TFA=$(realpath "$2"); VENV=$(realpath "$3"); OUT=$(realpath -m "$4")
HERE=$(cd "$(dirname "$0")/.." && pwd)
export CROSS_COMPILE=aarch64-linux-gnu- PATH="$VENV/bin:$PATH"
mkdir -p "$OUT"

make -C "$TFA" -s PLAT=sun50i_h616 DEBUG=0 bl31
BL31="$TFA/build/sun50i_h616/release/bl31.bin"
[ -s "$BL31" ] || { echo "No bl31.bin"; exit 1; }

cp "$HERE/dts/sun50i-h618-x96h.dts" "$UB/dts/upstream/src/arm64/allwinner/"
B="$OUT/uboot-build"
make -C "$UB" O="$B" -s transpeed-8k618-t_defconfig
"$UB/scripts/kconfig/merge_config.sh" -m -O "$B" "$B/.config" "$HERE/uboot/x96h.config" > /dev/null
make -C "$UB" O="$B" -s olddefconfig
missing=0
while IFS= read -r line; do
	case "$line" in CONFIG_*=*|"# CONFIG_"*" is not set") ;; *) continue ;; esac
	grep -qxF "$line" "$B/.config" || { echo "Not set: $line"; missing=1; }
done < "$HERE/uboot/x96h.config"
[ $missing = 0 ] || exit 1

make -C "$UB" O="$B" -s -j"$(nproc)" BL31="$BL31" SCP=/dev/null
cp "$B/u-boot-sunxi-with-spl.bin" "$OUT/"
echo "UBOOT-OK $(stat -c %s "$OUT/u-boot-sunxi-with-spl.bin") bytes"
