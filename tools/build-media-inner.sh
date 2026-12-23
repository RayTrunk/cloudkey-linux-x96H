#!/bin/sh
# Started by build-media.sh inside the amd64 build chroot: cross builds ffmpeg and mpv (sources in /src) into $PREFIX.
set -eu
PREFIX=/opt/cloudkey-media
T=aarch64-linux-gnu
J=$(nproc)
export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig
rm -rf "$PREFIX"

cd /src/ffmpeg
./configure --prefix=$PREFIX --enable-cross-compile --cross-prefix=$T- --arch=aarch64 --target-os=linux \
	--pkg-config=$T-pkg-config --extra-ldflags="-Wl,-rpath,$PREFIX/lib" \
	--enable-shared --disable-static --disable-doc --disable-debug --disable-autodetect --disable-ffplay \
	--enable-v4l2-request --enable-libdrm --enable-libudev --enable-v4l2-m2m \
	--enable-gnutls --enable-libdav1d --enable-zlib --enable-bzlib --enable-alsa \
	--disable-encoders --enable-encoder=png,mjpeg,rawvideo,wrapped_avframe,pcm_s16le \
	--disable-muxers --enable-muxer=null,rawvideo,framemd5,framecrc,image2,wav,mpegts,matroska,webm,mp4
grep -E '^#define CONFIG_[A-Z0-9]+_V4L2REQUEST_HWACCEL' config_components.h
make -s -j"$J"
make -s install

cat > /src/cross.ini <<INI
[binaries]
c = '$T-gcc'
cpp = '$T-g++'
ar = '$T-ar'
strip = '$T-strip'
pkg-config = '$T-pkg-config'
[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'cortex-a53'
endian = 'little'
INI
cd /src/mpv
rm -rf build
meson setup build --cross-file /src/cross.ini --prefix=$PREFIX --libdir=lib --buildtype=release --strip \
	-Dc_link_args="-Wl,-rpath,$PREFIX/lib" -Dauto_features=disabled -Dmanpage-build=disabled -Dlibmpv=true \
	-Dgl=enabled -Degl=enabled -Degl-drm=enabled -Dgbm=enabled -Ddrm=enabled -Dv4l2request=enabled \
	-Dalsa=enabled -Dlua=enabled -Dzlib=enabled -Diconv=enabled
ninja -C build
meson install -C build --quiet

# Defaults for a TV box without a desktop: decode in hardware, hand the frames straight to a display
# overlay plane. The default scalers are too slow for small Mali GPUs, hence profile=fast.
cat > $PREFIX/etc/mpv/mpv.conf <<CONF
vo=gpu
gpu-context=drm
hwdec=v4l2request
gpu-hwdec-interop=v4l2request-overlay
profile=fast
CONF
install -D -m 644 -t $PREFIX/share/doc/ffmpeg /src/ffmpeg/COPYING.LGPLv2.1 /src/ffmpeg/LICENSE.md
install -D -m 644 -t $PREFIX/share/doc/mpv /src/mpv/LICENSE.GPL /src/mpv/LICENSE.LGPL /src/mpv/Copyright
$T-readelf -d $PREFIX/bin/mpv | grep -E 'NEEDED|RUNPATH|RPATH'
