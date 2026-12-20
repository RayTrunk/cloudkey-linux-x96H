#!/bin/bash
# Builds the SD card image for the X96H from rootfs.tar and the mainline U-Boot.
#
# Usage: build-image.sh ROOTFS_TAR UBOOT_BIN OUT_IMG [ROOT_SIZE]
#   UBOOT_BIN   u-boot-sunxi-with-spl.bin of tools/build-uboot.sh (SPL with "eGON.BT0" header), written at 8 KiB
#   ROOT_SIZE   size of the root filesystem, default 2G; cloudkey-firstboot grows it to the card
# Layout: MBR (a GPT would overlap the SPL at sector 16), one Linux partition from sector 32768 (16 MiB).
# The PARTUUID of that partition (random disk id + "-01") is written to /etc/fstab and /boot/extlinux/extlinux.conf.
set -euo pipefail
export PATH=/usr/sbin:/sbin:$PATH

TAR=$(realpath "${1:?rootfs.tar is missing}")
UB=$(realpath "${2:?u-boot-sunxi-with-spl.bin is missing}")
OUT=$(realpath -m "${3:?output image is missing}")
SIZE=${4:-2G}
START=32768			# first sector of the root partition
UB_OFFSET=8192			# bytes

[ "$(dd if="$UB" bs=1 skip=4 count=8 status=none)" = eGON.BT0 ] || { echo "no Allwinner SPL (eGON.BT0) in $UB" >&2; exit 1; }
[ "$(stat -c %s "$UB")" -lt $(( START * 512 - UB_OFFSET )) ] || { echo "U-Boot does not fit before sector $START" >&2; exit 1; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
DISKID=$(od -An -tx4 -N4 /dev/urandom | tr -d ' ')
PARTUUID=$DISKID-01

# --- root filesystem from the tarball, then put the PARTUUID into two files ---
mke2fs -q -t ext4 -O ^orphan_file -L rootfs -d "$TAR" "$TMP/root.ext4" "$SIZE"
for f in etc/fstab boot/extlinux/extlinux.conf; do
	tar -xOf "$TAR" "./$f" | sed "s/@ROOT_PARTUUID@/$PARTUUID/g" > "$TMP/${f##*/}"
	grep -q "$PARTUUID" "$TMP/${f##*/}" || { echo "no @ROOT_PARTUUID@ in $f" >&2; exit 1; }
	d=${f%/*}
	debugfs -w "$TMP/root.ext4" -f - > /dev/null <<-END
		cd /$d
		rm ${f##*/}
		write $TMP/${f##*/} ${f##*/}
		sif ${f##*/} uid 0
		sif ${f##*/} gid 0
		sif ${f##*/} mode 0100644
	END
	debugfs -R "cat /$f" "$TMP/root.ext4" 2>/dev/null | cmp -s - "$TMP/${f##*/}" || { echo "writing $f into the filesystem failed" >&2; exit 1; }
done
e2fsck -fn "$TMP/root.ext4" > /dev/null

# --- disk: MBR, U-Boot, partition ---
ROOT_BYTES=$(stat -c %s "$TMP/root.ext4")
rm -f "$OUT"
truncate -s $(( START * 512 + ROOT_BYTES )) "$OUT"
sfdisk -q "$OUT" <<-END
	label: dos
	label-id: 0x$DISKID
	start=$START, size=$(( ROOT_BYTES / 512 )), type=83
END
dd if="$UB" of="$OUT" bs=1024 seek=$(( UB_OFFSET / 1024 )) conv=notrunc status=none
dd if="$TMP/root.ext4" of="$OUT" bs=4M seek=$(( START * 512 )) oflag=seek_bytes conv=notrunc status=none

sfdisk -d "$OUT"
echo "PARTUUID $PARTUUID"
sha256sum "$OUT"
echo IMAGE-OK
