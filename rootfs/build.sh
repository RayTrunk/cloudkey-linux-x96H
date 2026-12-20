#!/bin/bash
# Builds a minimal Debian 13 (trixie) arm64 rootfs for the X96H (Allwinner H618).
# Usage: build.sh KERNEL_OUT WIFI_TGZ FIRMWARE_DIR [authorized_keys]
#   KERNEL_OUT    output of tools/build-kernel.sh: Image-*, sun50i-h618-x96h.dtb, config-*, modules-*.tar.gz
#   WIFI_TGZ      output of tools/build-aic8800.sh: aic8800-<krel>.tgz
#   FIRMWARE_DIR  firmware from tools/fetch-aic8800.sh (contains aic8800D80/)
# Result: rootfs.tar. /etc/fstab and /boot/extlinux/extlinux.conf contain @ROOT_PARTUUID@,
# the image build replaces it with the PARTUUID of the root partition.
set -euo pipefail
KOUT=$(realpath "${1:?kernel output directory is missing}")
WIFI=$(realpath "${2:?WiFi module archive is missing}")
FW=$(realpath "${3:?firmware directory is missing}")
KEYS="${4:+$(realpath "$4")}"
cd "$(dirname "$0")"
DTB=sun50i-h618-x96h.dtb

IMAGE=$(ls "$KOUT"/Image-* | head -n1)
KREL=${IMAGE##*/Image-}
for f in "$KOUT/$DTB" "$KOUT/config-$KREL" "$KOUT/modules-$KREL.tar.gz"; do
	[ -f "$f" ] || { echo "missing: $f" >&2; exit 1; }
done
grep -qx 'updates/aic8800/aic8800_fdrv.ko' <<< "$(tar -tzf "$WIFI")" || { echo "not a WiFi module archive: $WIFI" >&2; exit 1; }
ls "$FW"/aic8800D80/*.bin > /dev/null

rm -f rootfs.tar
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
chmod 755 "$TMP"
gunzip -c "$KOUT/modules-$KREL.tar.gz" > "$TMP/modules.tar"	# lib/modules/$KREL/...
gunzip -c "$WIFI" > "$TMP/wifi.tar"				# updates/aic8800/*.ko
mkdir -p "$TMP/boot/dtb/allwinner" "$TMP/boot/extlinux" "$TMP/firmware"
cp -r "$FW"/aic8800D80 "$TMP/firmware/"
cp "$IMAGE" "$TMP/boot/Image"
cp "$KOUT/$DTB" "$TMP/boot/dtb/allwinner/"
cp "$KOUT/config-$KREL" "$TMP/boot/"
APPEND="root=PARTUUID=@ROOT_PARTUUID@ rootwait ro console=ttyS0,115200 console=tty1 consoleblank=0 loglevel=3 cma=128M"
cat > "$TMP/boot/extlinux/extlinux.conf" <<-END
	# U-Boot menu. "previous" is the kernel before the last kernel update.
	menu title X96H
	timeout 20
	default linux

	label linux
	  menu label Debian, current kernel
	  kernel /boot/Image
	  fdt /boot/dtb/allwinner/$DTB
	  append $APPEND

	label previous
	  menu label Debian, previous kernel
	  kernel /boot/Image.old
	  fdt /boot/dtb/allwinner/$DTB.old
	  append $APPEND
END

# sync-in keeps the owner and, from a Windows drive, also the mode: set both for the image
OVERLAY_FILES=$(cd overlay && find . -mindepth 1 -printf '/%P ')
HOOKS=(
  --customize-hook="echo x96h > \"\$1/etc/hostname\""
  --customize-hook="printf \"127.0.0.1\tlocalhost\n127.0.1.1\tx96h\n\" > \"\$1/etc/hosts\""
  --customize-hook="printf \"PARTUUID=@ROOT_PARTUUID@\t/\text4\tdefaults,noatime\t0\t1\n\" > \"\$1/etc/fstab\""
  --customize-hook="sync-in overlay /"
  # sync-in also gives / the owner and mode of the overlay directory
  --customize-hook="chroot \"\$1\" sh -c 'chown root:root / && chmod 755 /'"
  --customize-hook="chroot \"\$1\" chown -h root:root $OVERLAY_FILES"
  --customize-hook="cd \"\$1\" && for f in $OVERLAY_FILES; do f=.\$f; if [ -d \"\$f\" ] || [ \"\${f#./usr/local/sbin/}\" != \"\$f\" ] || [ \"\${f#./usr/lib/systemd/system-shutdown/}\" != \"\$f\" ] || [ \"\${f#./etc/update-motd.d/}\" != \"\$f\" ]; then chmod 755 \"\$f\"; else chmod 644 \"\$f\"; fi; done"
  # login overview: 20-cloudkey-sysinfo shows the kernel, so no uname line and no long text from Debian
  --customize-hook="rm -f \"\$1/etc/update-motd.d/10-uname\" && : > \"\$1/etc/motd\""
  --customize-hook="sync-in $TMP/boot /boot"
  --customize-hook="chroot \"\$1\" chown -R root:root /boot"
  --customize-hook="tar-in $TMP/modules.tar /usr"
  --customize-hook="tar-in $TMP/wifi.tar /usr/lib/modules/$KREL"
  # tar-in keeps the owners of the archives, also of /usr/lib
  --customize-hook="chroot \"\$1\" sh -c 'chown root:root /usr/lib && chmod 755 /usr/lib && chown -R root:root /usr/lib/modules'"
  --customize-hook="chroot \"\$1\" depmod -a $KREL"
  # the driver looks for its firmware in /lib/firmware/aic8800_fw/SDIO/<chip>
  --customize-hook="mkdir -p \"\$1/usr/lib/firmware/aic8800_fw/SDIO\""
  --customize-hook="sync-in $TMP/firmware /usr/lib/firmware/aic8800_fw/SDIO"
  --customize-hook="chroot \"\$1\" sh -c 'chown -R root:root /usr/lib/firmware/aic8800_fw && find /usr/lib/firmware/aic8800_fw -type d -exec chmod 755 {} + && find /usr/lib/firmware/aic8800_fw -type f -exec chmod 644 {} +'"
  # our kernel only knows the upstream signature of the WiFi regulatory database, not the one of Debian
  --customize-hook="chroot \"\$1\" update-alternatives --set regulatory.db /lib/firmware/regulatory.db-upstream"
  --customize-hook="rm -f \"\$1\"/etc/ssh/ssh_host_*"
  # root has no password, but only for the first login on the console: cloudkey-setup creates the user and locks root
  --customize-hook="chroot \"\$1\" passwd -d root"
  --customize-hook="touch \"\$1/etc/cloudkey-firstboot\" \"\$1/etc/cloudkey-setup\""
  --customize-hook="chroot \"\$1\" systemctl enable systemd-networkd systemd-resolved systemd-timesyncd ssh cloudkey-firstboot cloudkey-display"
  --customize-hook="ln -sf /run/systemd/resolve/stub-resolv.conf \"\$1/etc/resolv.conf\""
)
if [ -n "$KEYS" ]; then
  HOOKS+=(--customize-hook="mkdir -p -m 700 \"\$1/root/.ssh\"" --customize-hook="upload $KEYS /root/.ssh/authorized_keys" --customize-hook="chmod 600 \"\$1/root/.ssh/authorized_keys\"")
fi
mmdebstrap --mode=unshare --arch=arm64 --variant=minbase \
  --include=systemd-sysv,udev,dbus,systemd-resolved,systemd-timesyncd,openssh-server,iproute2,iputils-ping,kmod,ca-certificates,curl,nano,less,procps,e2fsprogs,util-linux,fdisk,sudo,apt-utils,wireless-regdb,linux-sysctl-defaults,iw,wpasupplicant,whiptail,cloud-guest-utils,device-tree-compiler,ethtool,alsa-utils,python3-libgpiod \
  "${HOOKS[@]}" \
  trixie rootfs.tar \
  "deb http://deb.debian.org/debian trixie main non-free-firmware" \
  "deb http://deb.debian.org/debian trixie-updates main non-free-firmware" \
  "deb http://security.debian.org/debian-security trixie-security main non-free-firmware"
ls -la rootfs.tar
echo "kernel $KREL"
echo BUILD-OK
