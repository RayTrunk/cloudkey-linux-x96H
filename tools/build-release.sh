#!/bin/bash
# Collects the files of a GitHub release, as cloudkey-update downloads them.
#
# Usage: build-release.sh KERNEL_OUT WIFI_TGZ SD_IMAGE OUT_DIR
#   KERNEL_OUT  output of tools/build-kernel.sh (Image-<krel>, sun50i-h618-x96h.dtb, modules/)
#   WIFI_TGZ    output of tools/build-aic8800.sh for the same kernel
#   SD_IMAGE    output of tools/build-image.sh
# Result in OUT_DIR: Image, sun50i-h618-x96h.dtb, modules.tar.gz (<krel>/... with the WiFi modules),
# cloudkey-linux-x96h-<krel>.img.xz and SHA256SUMS.
set -euo pipefail
export PATH=/usr/sbin:/sbin:$PATH
KOUT=$(realpath "${1:?kernel output is missing}")
WIFI=$(realpath "${2:?WiFi module archive is missing}")
IMG=$(realpath "${3:?SD card image is missing}")
OUT=$(realpath -m "${4:?output directory is missing}")

mapfile -t IMAGES < <(ls "$KOUT"/Image-*)
[ ${#IMAGES[@]} = 1 ] || { echo "expected one Image-* in $KOUT, found ${#IMAGES[@]}" >&2; exit 1; }
KREL=${IMAGES[0]##*/Image-}
[ -d "$KOUT/modules/lib/modules/$KREL" ] || { echo "modules of $KREL missing in $KOUT/modules" >&2; exit 1; }
grep -aq "Linux version $KREL " "${IMAGES[0]}" || { echo "Image-$KREL does not contain its version string" >&2; exit 1; }

STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/lib/modules" "$OUT"
cp -a "$KOUT/modules/lib/modules/$KREL" "$STAGE/lib/modules/"
tar -xzf "$WIFI" -C "$STAGE/lib/modules/$KREL" --no-same-owner
vm=$(modinfo -F vermagic "$STAGE/lib/modules/$KREL/updates/aic8800/aic8800_fdrv.ko")
case "$vm" in "$KREL "*) ;; *) echo "WiFi modules are for another kernel: $vm" >&2; exit 1 ;; esac
depmod -b "$STAGE" "$KREL"
grep -q 'updates/aic8800/aic8800_fdrv.ko' "$STAGE/lib/modules/$KREL/modules.dep" || { echo "depmod did not pick up the WiFi modules" >&2; exit 1; }

rm -f "$OUT"/Image "$OUT"/sun50i-h618-x96h.dtb "$OUT"/modules.tar.gz "$OUT"/*.img.xz "$OUT"/SHA256SUMS
cp "${IMAGES[0]}" "$OUT/Image"
cp "$KOUT/sun50i-h618-x96h.dtb" "$OUT/"
tar -C "$STAGE/lib/modules" --owner=0 --group=0 -czf "$OUT/modules.tar.gz" "$KREL"
xz -T0 -6 -c "$IMG" > "$OUT/cloudkey-linux-x96h-$KREL.img.xz"
(cd "$OUT" && sha256sum Image sun50i-h618-x96h.dtb modules.tar.gz "cloudkey-linux-x96h-$KREL.img.xz" > SHA256SUMS)
ls -la "$OUT"
cat "$OUT/SHA256SUMS"
echo "RELEASE-OK $KREL"
