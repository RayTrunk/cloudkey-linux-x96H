# Debian 13 with Linux 7.3 for the X96H TV box

Plain Debian 13 "trixie" (arm64) with a mainline based Linux 7.3 kernel and mainline U-Boot for the
X96H (Allwinner H618). It starts from a microSD card and can then be installed on the internal eMMC.

Unofficial project, not affiliated with or endorsed by the makers of the box, Allwinner or AICSemi.
**Use at your own risk.**

Tested on one box (board `YB927_141_V1.1`) with 4 GB RAM, 32 GB eMMC and the AIC8800D80 WiFi and
Bluetooth chip. Boxes sold under the same name with another board or WiFi chip may not work.

![fastfetch on the X96H: Debian 13, Linux 7.3.6, sun50i-h618 with 4 cores at 1.42 GHz, Mali GPU, 3.83 GiB RAM](docs/images/fastfetch.png)

## Status

| Feature | Status |
|---|---|
| CPU frequency scaling | works, 480-1416 MHz (1512 MHz is not allowed for the speed bin of this chip) |
| eMMC | works, HS200 at 150 MHz, about 87 MB/s |
| microSD card | works, high speed at 50 MHz, about 21 MB/s (the board cannot switch the card to 1.8 V) |
| Ethernet | works, 100 Mbit/s (internal AC300 PHY), about 84 Mbit/s |
| HDMI picture and sound | works |
| Analog audio (AV jack) | driver loads, untested |
| WiFi | works, 2.4 and 5 GHz networks found; about 30-50 Mbit/s on 2.4 GHz; SDIO in UHS SDR50 mode (100 MHz) |
| Bluetooth | works, device search with names; pairing untested |
| USB | works, both ports (USB 2.0) |
| Front display | works: time, LAN, WiFi, USB and card icons, see [Front display](#front-display) |
| Power off | works |
| GPU (Mali-G31, `panfrost`) | works with Mesa (OpenGL ES 3.1), not included in the image |
| Video decoder (`cedrus`) | H.264 works with mpv and ffmpeg, see [Video playback](#video-playback), not included in the image; H.265, MPEG-2 and VP8 are offered by the driver but untested; no VP9 and AV1 |
| IR remote | works with the [TV interface](#tv-interface-optional): NEC, RC-5, RC-6, JVC, Sony, Sanyo and Sharp; new remotes are taught in its settings |
| S/PDIF | not supported yet |
| eMMC installer | works, installed and started from the eMMC without a card on one device |
| Kernel updates and rollback | untested on this box, only the check for a new release was tried |

## Installation

You need a microSD card of at least 4 GB and either an HDMI screen with a USB keyboard or a serial
console (115200 baud, pads `RX TX GND` on the bottom of the board).

1. Download `cloudkey-linux-x96h-*.img.xz` from the [latest release](../../releases/latest) and write
   it to the card, e.g. with balenaEtcher or Raspberry Pi Imager. On Linux:

   ```sh
   xzcat cloudkey-linux-x96h-*.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync
   ```

2. Insert the card and connect power. The boot ROM of the H618 checks the card before the eMMC, so with
   a card inserted the box starts from the card and the system on the eMMC is not changed. The first
   start grows the filesystem to the size of the card.
3. Log in on the screen or the serial console as `root`, **without a password**. This works only on the
   first login and only on the console, not over SSH. A dialog asks for your user name and password,
   then `root` is locked.
4. Log in with your user (also `ssh USERNAME@IP`, the address is shown after the login) and run
   `sudo cloudkey-config` to set the time zone, WiFi and more, see [Settings](#settings).

After every login an overview shows the kernel, temperature, memory, storage and network addresses.

### TV interface (optional)

[cloudkey-media](https://github.com/RayTrunk/cloudkey-media) turns the box into a TV box with live TV, YouTube, radio,
news and weather. The image already knows the
[package repository](https://github.com/RayTrunk/cloudkey-apt) it comes from:

```sh
sudo apt update
sudo apt install cloudkey-media cloudkey-mpv
sudo apt install --no-install-recommends cog gstreamer1.0-alsa gstreamer1.0-gl \
    gstreamer1.0-plugins-bad gstreamer1.0-plugins-good   # only for YouTube
sudo systemctl enable --now cloudkey-media@$USER   # starts it on the TV, now and at every boot
```

### Installing on the eMMC

> **This erases everything on the eMMC, including the Android system of the box.**

Start Debian from the card, then:

```sh
sudo cloudkey-install-emmc --check   # only checks, writes nothing
sudo cloudkey-install-emmc           # asks you to type ERASE, then copies the running system
```

The installer saves the first 32 MiB of the eMMC (partition table and Android boot loader) and the
eMMC boot partitions to `/root/emmc-backup-*` on the card, writes the U-Boot of the card to 8 KiB,
creates one partition and copies Debian with all users and settings. **Copy the backup from the card
to a safe place** before you write a new image to that card. Then switch off, remove the card and
start again. A card that is inserted always has priority, so a card with this image is also your
emergency system.

Going back to Android needs the stock firmware and the Allwinner flashing tools; this is not covered here.

## Settings

```sh
sudo cloudkey-config
```

A menu for the device name, password, time zone, time servers and language, a fixed address for the
network cable, WiFi, Bluetooth, the eMMC installer and kernel updates. A new fixed address must be
confirmed: without an answer within 3 minutes the previous setting returns.

## Updates

`sudo apt update && sudo apt full-upgrade` updates Debian, but **not the kernel**. The kernel is
part of the releases of this project:

```sh
sudo cloudkey-update --check      # is there a newer kernel?
sudo cloudkey-update              # install it, then: sudo reboot
sudo cloudkey-update --rollback   # back to the previous kernel
```

The download is checked against `SHA256SUMS`. The new kernel, device tree and modules are installed
next to the old ones: `/boot/Image.old` stays as the way back, also selectable as `previous` in the
U-Boot menu on the serial console. `--file DIR` installs `Image`, `sun50i-h618-x96h.dtb` and
`modules.tar.gz` from a local directory.

## WiFi and Bluetooth

The driver and the firmware are included.

```sh
sudo cloudkey-wifi   # search for networks and connect
sudo cloudkey-blue   # install bluez, search, pair, connect and remove devices
```

`cloudkey-wifi --status` shows the connection, `--off` deletes it. The network cable has priority as
long as it is plugged in.

## Front display

`cloudkey-display.service` drives the AiP1628 display driver over three GPIOs (STB PC12, CLK PC7,
DIO PC2) and shows:

- the time (HH:MM with a blinking colon; `--:--` until the clock is set over the network), in the time
  zone set with `cloudkey-config`
- LAN while a network cable has a link, WiFi (dot and inner arc when connected, outer arcs with a good
  signal), USB while a USB device is plugged in, CARD while a microSD card is inserted

`CLOUDKEY_DISPLAY_BRIGHTNESS=0..7` in a drop-in of the service sets the brightness (default 4);
`sudo systemctl disable --now cloudkey-display` switches the display off.

## Video playback

The ffmpeg and mpv packages of Debian 13 cannot use the video decoder of this chip through the V4L2
request API. `tools/build-media.sh` builds ffmpeg 7.1.5 and mpv 0.40 with this support, without a
desktop. The interface is the same for all stateless decoders in the kernel; the build also works on
the X88 Pro 13.

The settings of the package put the decoded frames directly on a display plane. The display driver of
the H618 cannot show video this way yet, so mpv needs `--gpu-hwdec-interop=v4l2request` on this box:
the GPU then draws the picture. `cloudkey-media` does this by itself from version 0.1.30.

H.264 720p60 on the X96H:

| | Software | Hardware |
|---|---|---|
| Decoding 1800 frames | 8.9 s, 33.5 s CPU time | 5.3 s, 1.7 s CPU time |

Live TV in 1080p50 plays smoothly on a 1080p60 screen with 43 % of one CPU core. 1080p60 and 4K are untested.

Download `cloudkey-media-arm64.tar.gz` from the [latest release](../../releases/latest) to the box, or
build it yourself (see [Building](#building)), then install it:

```sh
sudo tar -xzf cloudkey-media-arm64.tar.gz -C / --no-same-owner
sudo apt install libasound2t64 libass9 libbz2-1.0 libdav1d7 libdisplay-info2 libdrm2 libegl1 libgbm1 \
    libgnutls30t64 liblua5.2-0 libplacebo349 libudev1 zlib1g libgl1-mesa-dri libegl-mesa0 libgles2
sudo /opt/cloudkey-media/bin/mpv --gpu-hwdec-interop=v4l2request VIDEO
```

Run it on the console, not inside a desktop. For YouTube, install a current
[yt-dlp](https://github.com/yt-dlp/yt-dlp) (the one in Debian 13 was too old in our test) and select
H.264, for example `--ytdl-format=298+140` for 720p60. The defaults are in
`/opt/cloudkey-media/etc/mpv/mpv.conf`; without `profile=fast` the scaling of
mpv is too slow for the Mali-G31 and most frames are dropped.

ffmpeg can copy streams into MP4, Matroska, WebM and MPEG-TS files, which yt-dlp needs to join picture and
sound (`--ffmpeg-location /opt/cloudkey-media/bin`). It has no encoders for H.264, VP9, AAC or Opus.

mpv needs access to the GPU (`/dev/dri/renderD128`, group `render`), otherwise it falls back to software
rendering and drops most frames. The first image, from 2026-12-20, did not add the first user to this group; fix it
once with `sudo usermod -aG render $USER` and log in again.

## Fixes compared to other images

- WiFi: the pins of the SDIO bus (port G) get their 1.8 V supply, without it the AIC8800 does not answer.
- WiFi driver: the SDIO clock is limited to what the bus mode and the host allow, instead of the fixed
  value of the vendor driver.
- USB: the 5 V supply of the ports (switched by PH8) and the third and fourth USB controllers are
  enabled; the device tree of the reference board has neither.
- microSD card detect on PF6, DRAM supply at 1.5 V.
- HDMI sound: the audio hub of the H616 display pipeline is enabled.
- Front display driver (see above). The pins were found by probing the GPIOs, because the factory
  device tree was erased together with Android before the display pins were noted.
- Kernel messages stay off the console (`loglevel=3`), so they do not cover the login.

## Building

Requires Debian 13 (WSL works) with `gcc-aarch64-linux-gnu`, `mmdebstrap`, `qemu-user-static`,
`device-tree-compiler`, `swig`, `python3-pyelftools` and the usual kernel build packages. All sources
are listed in [kernel/SOURCES](kernel/SOURCES).

1. **Boot loader:** check out U-Boot `v2026.10` and TF-A `v2.16.0`, then
   `tools/build-uboot.sh UBOOT_TREE TFA_TREE PYTHON_VENV OUT_DIR`
2. **Kernel tree:** check out Linux `v7.3.6`, then
   `tools/apply-armbian-sunxi.sh LINUX_TREE ARMBIAN_BUILD/patch/kernel/archive/sunxi-7.3`
3. **Kernel:** `tools/build-kernel.sh LINUX_TREE BUILD_DIR OUT_DIR` (configuration: `kernel/config`
   plus `kernel/x96h.config`, device tree: `dts/sun50i-h618-x96h.dts`)
4. **WiFi driver:** `tools/fetch-aic8800.sh AIC_DIR`, then
   `tools/build-aic8800.sh AIC_DIR/src BUILD_DIR AIC_DIR`
5. **Root filesystem:** `rootfs/build.sh OUT_DIR AIC_DIR/aic8800-KERNEL.tgz AIC_DIR/firmware`
   (optionally with your own `authorized_keys` file). The released images use the shared root filesystem
   of [cloudkey-rootfs](https://github.com/RayTrunk/cloudkey-rootfs) instead, with boot logo and package repository.
6. **SD card image:** `tools/build-image.sh rootfs/rootfs.tar OUT_DIR/u-boot-sunxi-with-spl.bin IMAGE.img`
7. **Release files:** `tools/build-release.sh OUT_DIR AIC_DIR/aic8800-KERNEL.tgz IMAGE.img RELEASE_DIR`
8. **Video playback (optional):** `tools/build-media.sh WORK_DIR`, needs an amd64 host, user namespaces
   and about 2 GB; the result is `WORK_DIR/cloudkey-media-arm64.tar.gz`

`tools/build-rescue.sh` and `tools/build-rescue-sd.sh` build a small rescue system (kernel with a
busybox initramfs) that was used to bring up the board.

## Credits and licenses

Built on [Linux](https://kernel.org), the sunxi patches of [Armbian](https://github.com/armbian/build),
[U-Boot](https://u-boot.org), [Trusted Firmware-A](https://www.trustedfirmware.org), the AIC8800
driver packaging of [radxa-pkg/aic8800](https://github.com/radxa-pkg/aic8800), the V4L2 request
support for [ffmpeg](https://github.com/Kwiboo/FFmpeg) and
[mpv](https://github.com/mpv-player/mpv/pull/14690) and
[Debian](https://www.debian.org). The `cloudkey-*` programs come from
[UCKG2PLUS](https://github.com/RayTrunk/UCKG2PLUS).

The scripts and documentation in this repository are under the [MIT license](LICENSE). This does not
cover `dts/` (GPL-2.0+ OR MIT, as marked), the driver patches in `patches/aic8800` (GPL-2.0) and the mpv
patch in `patches/mpv` (the license of mpv). The kernel, the AIC8800 driver (GPL-2.0), U-Boot (GPL-2.0+), TF-A (BSD-3-Clause) and the Debian packages in the
released images keep their own licenses; their sources are the upstream versions in
[kernel/SOURCES](kernel/SOURCES) plus the files in this repository.

The firmware of the AIC8800 WiFi and Bluetooth chip is included in the images as it is distributed by
radxa-pkg/aic8800. It is not part of this repository and its copyright stays with AICSemi. If you
hold rights to it and object to its distribution, please open an issue.
