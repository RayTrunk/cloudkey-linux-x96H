#!/bin/bash
# SD card image with mainline U-Boot and the rescue kernel for the X96H.
# Layout: U-Boot with SPL at 8 KiB (read by the boot ROM), MBR, one FAT32 partition from 4 MiB with
# extlinux/extlinux.conf, Image and the device tree.
# Usage: tools/build-rescue-sd.sh UBOOT_BIN RESCUE_OUT_DIR MTOOLS_BIN_DIR OUTPUT.img
set -euo pipefail
[ $# -eq 4 ] || { sed -n 2,5p "$0"; exit 1; }
UB=$(realpath "$1"); IN=$(realpath "$2"); MT=$(realpath "$3"); IMG=$(realpath -m "$4")
DTB=sun50i-h618-x96h.dtb
for f in "$UB" "$IN/Image" "$IN/$DTB"; do [ -s "$f" ] || { echo "Missing: $f"; exit 1; }; done
[ "$(stat -c %s "$UB")" -lt $((4096 * 1024 - 8192)) ] || { echo "U-Boot does not fit below 4 MiB"; exit 1; }
export PATH="$MT:$PATH" MTOOLS_SKIP_CHECK=1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT

cat > "$W/extlinux.conf" <<'EOF'
default rescue
timeout 1
label rescue
	kernel /Image
	fdt /sun50i-h618-x96h.dtb
	append console=ttyS0,115200n8 earlycon rdinit=/init loglevel=7
EOF

SIZE_MB=256
rm -f "$IMG"
truncate -s ${SIZE_MB}M "$IMG"
echo 'label: dos
start=8192, type=c, bootable' | sfdisk -q "$IMG"
FAT="$W/fat.img"
truncate -s $(( (SIZE_MB - 4) * 1024 * 1024 )) "$FAT"
mkfs.vfat -F 32 -n X96HRESCUE "$FAT" > /dev/null
mmd -i "$FAT" ::/extlinux
mcopy -i "$FAT" "$W/extlinux.conf" ::/extlinux/
mcopy -i "$FAT" "$IN/Image" "$IN/$DTB" ::/
mdir -i "$FAT" -b -/ ::/
dd if="$FAT" of="$IMG" bs=1M seek=4 conv=notrunc status=none
dd if="$UB" of="$IMG" bs=1024 seek=8 conv=notrunc status=none
sfdisk -l "$IMG" | tail -2
sha256sum "$IMG"
echo "SD-IMAGE-OK $IMG"
