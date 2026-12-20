#!/bin/bash
# Downloads the AIC8800 WiFi/BT driver (GPL) and firmware from radxa-pkg/aic8800 at a fixed commit,
# applies the Debian patch series of that repository and copies the SDIO driver and firmware.
# The X96H has an AIC8800D80 on SDIO (vendor 0xc8a1, device 0x0082).
#
# Usage: fetch-aic8800.sh <out-dir>
# Result: <out-dir>/src (driver for build-aic8800.sh), <out-dir>/firmware (for rootfs/build.sh,
#         goes to /usr/lib/firmware/aic8800_fw/SDIO)
set -euo pipefail

REPO=https://github.com/radxa-pkg/aic8800.git
COMMIT=d0b8883ce132d1d80b81ba1677a62ddf1f1d2cd9	# tag 5.0+git20260123.5f7be68d-12
OUT=$(realpath -m "${1:?out-dir is missing}")
export TMPDIR=/var/tmp

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
git -C "$W" init -q
git -C "$W" fetch -q --depth 1 "$REPO" "$COMMIT"
git -C "$W" checkout -q FETCH_HEAD
[ "$(git -C "$W" rev-parse HEAD)" = "$COMMIT" ] || { echo "wrong commit" >&2; exit 1; }
while read -r p; do
	case "$p" in ''|'#'*) continue ;; esac
	# only the SDIO driver is used; some USB hunks of the series do not apply on their own
	git -C "$W" apply --include='src/SDIO/*' --allow-empty "debian/patches/$p"
done < "$W/debian/patches/series"

rm -rf "$OUT/src" "$OUT/firmware"
mkdir -p "$OUT/src" "$OUT/firmware"
cp -a "$W/src/SDIO/driver_fw/driver/aic8800/." "$OUT/src/"
cp -a "$W/src/SDIO/driver_fw/fw/aic8800D80" "$OUT/firmware/"
cp "$W/LICENSE" "$OUT/src/LICENSE.radxa-pkg"
echo "$COMMIT" > "$OUT/COMMIT"
(cd "$OUT/firmware" && find . -type f | sort | xargs sha256sum) > "$OUT/firmware.sha256"
echo "AIC8800 driver and firmware in $OUT"
