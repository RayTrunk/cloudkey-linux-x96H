#!/bin/bash
# Build the AIC8800 SDIO WiFi/BT driver out of tree against our kernel build directory
# and pack the stripped modules.
#
# Usage: build-aic8800.sh <driver-src> <kernel-build-dir> <out-dir>
#   <driver-src>: <out-dir>/src of tools/fetch-aic8800.sh
# Result: <out-dir>/aic8800-<krel>.tgz with updates/aic8800/*.ko
set -euo pipefail

SRC=$(realpath "$1"); KBUILD=$(realpath "$2"); OUT=$(realpath -m "$3")
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- TMPDIR=/var/tmp
export LOCALVERSION=	# as in build-kernel.sh: no "+" for a git tree that is not on a tag

KREL=$(cat "$KBUILD/include/config/kernel.release")
# our fixes from patches/aic8800, applied once (a second run finds them applied)
for p in "$(dirname "$(realpath "$0")")"/../patches/aic8800/*.patch; do
	[ -f "$p" ] || continue
	if patch -d "$SRC" -p1 -R -s -f --dry-run < "$p" > /dev/null 2>&1; then continue; fi
	patch -d "$SRC" -p1 -s -N < "$p"
done
# warnings contain the names of header files: without the path of the build machine
KSRC=$(realpath "$KBUILD/source" 2> /dev/null || echo "$KBUILD")
make -C "$KBUILD" M="$SRC" KCFLAGS="-fmacro-prefix-map=$KSRC/=" -j"$(nproc)" modules

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
DEST="$STAGE/updates/aic8800"
mkdir -p "$DEST" "$OUT"
for ko in aic8800_bsp aic8800_fdrv aic8800_btlpm; do
	f=$(find "$SRC" -name "$ko.ko" | head -n1)
	[ -n "$f" ] || { echo "missing module $ko.ko" >&2; exit 1; }
	"${CROSS_COMPILE}strip" --strip-debug -o "$DEST/$ko.ko" "$f"
done

vm=$(modinfo -F vermagic "$DEST/aic8800_fdrv.ko")
case "$vm" in "$KREL "*) ;; *) echo "vermagic mismatch: $vm" >&2; exit 1 ;; esac

rm -f "$OUT"/aic8800-*.tgz
tar czf "$OUT/aic8800-$KREL.tgz" -C "$STAGE" updates
sha256sum "$OUT/aic8800-$KREL.tgz"
