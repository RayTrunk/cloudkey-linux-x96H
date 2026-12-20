#!/bin/bash
# Builds the cloudkey-linux-x96H kernel in WSL.
# Usage: build-kernel.sh <linux-tree> <build-dir> <output-dir>
#   <linux-tree>: Linux 7.3.6 with tools/apply-armbian-sunxi.sh applied
set -eu
T=$1 B=$2 O=$3
R=$(cd "$(dirname "$0")/.." && pwd)
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- TMPDIR=/var/tmp
export KBUILD_BUILD_USER=cloudkey-linux KBUILD_BUILD_HOST=x96H
export LOCALVERSION=	# set (empty): no "+" for a git tree that is not on a tag
cp "$R/dts/sun50i-h618-x96h.dts" "$T/arch/arm64/boot/dts/allwinner/"
grep -q sun50i-h618-x96h.dtb "$T/arch/arm64/boot/dts/allwinner/Makefile" ||
	echo 'dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h618-x96h.dtb' >> "$T/arch/arm64/boot/dts/allwinner/Makefile"
mkdir -p "$B" "$O"
cp "$R/kernel/config" "$B/.config"
(cd "$T" && scripts/kconfig/merge_config.sh -m -O "$B" "$B/.config" "$R/kernel/x96h.config" > /dev/null)
make -C "$T" O="$B" olddefconfig > /dev/null
for o in $(grep -E '^CONFIG_' "$R/kernel/x96h.config" | cut -d= -f1); do	# fragment must survive olddefconfig
	grep -qxF "$(grep -E "^$o=" "$R/kernel/x96h.config")" "$B/.config" || { echo "config $o not applied" >&2; exit 1; }
done
make -C "$T" O="$B" -j"$(nproc)" Image modules allwinner/sun50i-h618-x96h.dtb	# only the DTB of this box is needed
KREL=$(make -s -C "$T" O="$B" kernelrelease)
rm -rf "$O/modules" && make -C "$T" O="$B" INSTALL_MOD_PATH="$O/modules" INSTALL_MOD_STRIP=1 modules_install > /dev/null
rm -f "$O/modules/lib/modules/$KREL/build"
rm -f "$O"/Image-* "$O"/config-* "$O"/modules-*.tar.gz	# only the kernel just built, the rootfs build takes it from here
cp "$B/arch/arm64/boot/Image" "$O/Image-$KREL"
cp "$B/arch/arm64/boot/dts/allwinner/sun50i-h618-x96h.dtb" "$O/"
cp "$B/.config" "$O/config-$KREL"
tar -C "$O/modules" -czf "$O/modules-$KREL.tar.gz" lib
echo "built $KREL"
ls -l "$O"
