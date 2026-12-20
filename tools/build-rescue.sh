#!/bin/bash
# Build the rescue kernel (Image with built-in busybox initramfs) and the X96H device tree (dts/ is copied into the kernel tree).
# Usage: tools/build-rescue.sh LINUX_TREE BUILD_DIR BUSYBOX_ARM64 OUT_DIR
set -euo pipefail
[ $# -eq 4 ] || { sed -n 2,3p "$0"; exit 1; }
SRC=$(realpath "$1"); B=$(realpath -m "$2"); BB=$(realpath "$3"); OUT=$(realpath -m "$4")
HERE=$(cd "$(dirname "$0")/.." && pwd)
DTB=allwinner/sun50i-h618-x96h.dtb
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KBUILD_BUILD_USER=cloudkey-linux KBUILD_BUILD_HOST=x96H

file "$BB" | grep -q 'ARM aarch64.*statically linked' || { echo "Not a static arm64 busybox: $BB"; exit 1; }
mkdir -p "$B" "$OUT"
cp "$HERE/dts/sun50i-h618-x96h.dts" "$SRC/arch/arm64/boot/dts/allwinner/"

cat > "$B/initramfs.list" <<EOF
dir /bin 755 0 0
dir /dev 755 0 0
dir /proc 755 0 0
dir /sys 755 0 0
dir /tmp 1777 0 0
dir /mnt 755 0 0
dir /root 700 0 0
nod /dev/console 600 0 0 c 5 1
file /bin/busybox $BB 755 0 0
file /init $HERE/rootfs/rescue/init 755 0 0
EOF

make -C "$SRC" O="$B" -s defconfig
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$B" "$B/.config" "$HERE/kernel/rescue.config" > /dev/null
"$SRC/scripts/config" --file "$B/.config" --set-str INITRAMFS_SOURCE "$B/initramfs.list"
make -C "$SRC" O="$B" -s olddefconfig

# every option of the fragment must have survived olddefconfig
missing=0
while IFS= read -r line; do
	case "$line" in CONFIG_*=*) ;; *) continue ;; esac
	[ "${line%%=*}" = CONFIG_INITRAMFS_SOURCE ] && continue
	grep -qxF "$line" "$B/.config" || { echo "Not set: $line"; missing=1; }
done < "$HERE/kernel/rescue.config"
[ $missing = 0 ] || exit 1

make -C "$SRC" O="$B" -s -j"$(nproc)" Image "$DTB"
KREL=$(cat "$B/include/config/kernel.release")
cp "$B/arch/arm64/boot/Image" "$OUT/Image"
cp "$B/arch/arm64/boot/dts/$DTB" "$OUT/"
echo "BUILD-OK $KREL $(stat -c %s "$OUT/Image") bytes"
