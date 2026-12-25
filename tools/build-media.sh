#!/bin/bash
# Cross builds ffmpeg and mpv with V4L2 request API (stateless hardware decoder) support for arm64 Debian 13.
# Usage: build-media.sh WORK_DIR [CHROOT_DIR]
#   WORK_DIR    downloads, sources (WORK_DIR/src is replaced) and the result cloudkey-media-arm64.tar.gz
#   CHROOT_DIR  build chroot (about 1.5 GB, reused if it exists), default /var/tmp/cloudkey-media-chroot;
#               every directory above it must be accessible for other users
# Needs mmdebstrap with user namespaces (no root), curl, patch and an amd64 host.
set -euo pipefail
W=${1:?work directory is missing}
C=${2:-/var/tmp/cloudkey-media-chroot}
R=$(cd "$(dirname "$0")/.." && pwd)
export TMPDIR=/var/tmp
mkdir -p "$W/dl"; W=$(realpath "$W")
in_ns() { mmdebstrap --unshare-helper "$@"; }

fetch() {	# NAME SHA256 URL
	[ -f "$W/dl/$1" ] || { curl -fsSL -o "$W/dl/$1.part" "$3" && mv "$W/dl/$1.part" "$W/dl/$1"; }
	echo "$2  $W/dl/$1" | sha256sum -c -
}
D=https://deb.debian.org/debian/pool/main
fetch ffmpeg.tar.xz de668509caf9e35e3cd162473441fdb29538c6d96ed080292b3cf9e6fc5d558f "$D/f/ffmpeg/ffmpeg_7.1.5.orig.tar.xz"
fetch mpv.tar.gz 10a0f4654f62140a6dd4d380dcf0bbdbdcf6e697556863dc499c296182f081a3 "$D/m/mpv/mpv_0.40.0.orig.tar.gz"
fetch ffmpeg.patch 47767cd61fda5641cf8520203662fc78b68894f67fc37344d8c1770c98378c6d \
	https://github.com/Kwiboo/FFmpeg/compare/n7.1.3...fad85d9c76611c09b561167ab405c667a0dcdeb7.diff

rm -rf "$W/src" && mkdir -p "$W/src/ffmpeg" "$W/src/mpv"
tar -xf "$W/dl/ffmpeg.tar.xz" -C "$W/src/ffmpeg" --strip-components=1
tar -xf "$W/dl/mpv.tar.gz" -C "$W/src/mpv" --strip-components=1
patch -s -p1 -d "$W/src/ffmpeg" < "$W/dl/ffmpeg.patch"
patch -s -p1 -d "$W/src/ffmpeg" < "$R/patches/ffmpeg/v4l2m2m-pts-order.patch"
patch -s -p1 -d "$W/src/ffmpeg" < "$R/patches/ffmpeg/v4l2request-cedrus-width.patch"
patch -s -p1 -d "$W/src/mpv" < "$R/patches/mpv/v4l2request.patch"
cp "$R/tools/build-media-inner.sh" "$W/src/"

if [ ! -e "$C" ]; then
	P=crossbuild-essential-arm64,gcc,libc6-dev,make,meson,ninja-build,pkgconf,python3,file
	for l in libc6 libdrm libudev libgnutls28 libdav1d zlib1g libbz2 libass libplacebo libgbm libegl libgles \
		liblua5.2 libasound2 libdisplay-info; do
		P+=,$l-dev:arm64
	done
	mmdebstrap --mode=unshare --variant=apt --architectures=amd64,arm64 --include="$P" trixie "$C"
fi
in_ns rm -rf "$C/src"
in_ns mkdir "$C/src"
tar -C "$W/src" -c . | in_ns tar -C "$C/src" -x --no-same-owner
in_ns /usr/sbin/chroot "$C" /bin/sh /src/build-media-inner.sh

in_ns tar -C "$C" --sort=name --owner=0 --group=0 --numeric-owner --exclude='*/pkgconfig' -c \
	opt/cloudkey-media/bin opt/cloudkey-media/etc opt/cloudkey-media/lib opt/cloudkey-media/share/doc |
	gzip -9n > "$W/cloudkey-media-arm64.tar.gz"
ls -l "$W/cloudkey-media-arm64.tar.gz"
sha256sum "$W/cloudkey-media-arm64.tar.gz"
