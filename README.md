# Foggy Cliff

An unofficial SteamOS port for the **Razer Edge WiFi** (Snapdragon G3x Gen 1), by CheyOps Research. It builds on
[Zaviya](https://github.com/hashtagbasit/Zaviya) and [nicole-linux](https://github.com/aktundoruk/nicole-linux).

![Foggy Cliff OS](branding/art/logo-scene.png)

> **Not affiliated with or endorsed by Valve, Razer, Zaviya or nicole-linux.**  SteamOS and Steam are trademarks of Valve; Razer and Razer Edge are trademarks of Razer.

> **WARNING: install at your own risk.** Unlocking the bootloader and installing a custom ROM erases your device and can cause
> data loss, overheating, hardware or battery damage, or a device that no longer starts. It may also void your warranty. Some of this
> damage may be irreversible.
> Foggy Cliff is provided "as is", without warranty of any kind, express or implied. CheyOps Research is not liable for any damage, data loss or other harm that comes from installing or using it.
> By installing it, you accept these risks and take full responsibility for your device.

There is no ready-made image to download: SteamOS, Steam and the device's firmware may not be passed on. The scripts here
download the original files from where their makers publish them and build the image on your PC.

[What works](#what-works) · [What we did](#what-we-did) · [Build](#build) · [Install](#install) · [Back to Android](#back-to-android) · [Credits](#credits-and-license)

## What works

| | |
|---|---|
| Screen, touch, GPU, sound, fan, Wi-Fi | Yes |
| Game Mode and Desktop Mode | Yes |
| Sleep | Yes; waking up takes about 10 to 17 seconds |
| Kishi controller, also while charging through it | Yes |
| 60, 90, 120 and 144 Hz | Yes |
| Menus without a controller, also in a game | Hold both volume buttons for half a second: Steam menu. Again: quick menu. Again: closed |
| Foggy Cliff Control | Sleep, frame rate, speed, fan and the volume-button menu, in Game Mode's quick menu and in Desktop Mode's System Settings |
| Front camera, microphone | Yes; the camera is tested in Chromium |
| Bluetooth | Pairing works |
| Monitor or headset over USB-C | Not tested |
| SteamOS system updates | Off on purpose: they are built for other devices |

Many Windows games run, slowly: the Edge has 6 GB of memory, and x86 games are translated.

**Safety.** Android stays untouched on slot A. The Linux kernel refuses to write anywhere except Android's data partition and slot
B's three boot partitions. A guard on the Edge slows it down when it gets warm and switches it off at 95 °C chip or 45 °C battery.
No voltage or charging limit is changed. The installed system accepts no login from a PC.

## Background

nicole-linux made Linux run on the Edge, and Zaviya made SteamOS run on other Snapdragon handhelds. CheyOps Research put the two
together, so that SteamOS runs on the Edge, and made this for it:

- **Installing and building:** one command that builds everything, an installer that sends the system over USB and reads it back,
  startup from slot B with Android kept on slot A, and the way back to Android.
- **Drivers:** the touchscreen recovers by itself when it locks up, a charger behind a gamepad can take over the power supply, and the
  screen offers 60, 90, 120 and 144 Hz (nicole-linux's drivers, changed by us).
- **Speed and heat:** memory and cache speeds that follow the load, a scheduler that knows the big cores from the small ones, earlier throttling,
  and the guard that slows the Edge down or switches it off when the chip or battery gets too hot.
- **Foggy Cliff Control:** the panel in Game Mode and the page in System Settings.
- **Controls:** the Steam and quick menus on the volume buttons, a controller fix for old 32-bit games, and a desktop layout for the Kishi.
- **Desktop Mode on a small touchscreen:** fixes for the on-screen keyboard, and window buttons and margins that stay clear of the rounded corners.
- **Setup:** our own welcome tour, and Steam, desktop and game settings that the Edge makes itself after the first sign-in.
- **The look:** startup animation, logo, wallpaper, and colors for Steam and the desktop.
- **Remote debugging:** an optional app that is always visible while on and can be removed with a tap.

## What you need

- A **Razer Edge WiFi** (Tested with build 172, security update January 2025).
- A 64-bit Intel or AMD PC with Linux and **80 GB of free space**. About 8 GB of that is downloaded; the rest is for unpacking and building.
- Docker, plus these packages (names on Ubuntu and Debian):

      sudo apt install git curl zstd ffmpeg gcc-multilib qemu-user-static binfmt-support \
        network-manager python3-pil python3-numpy python3-scipy

- `adb` and `fastboot` from Google's [platform tools](https://developer.android.com/tools/releases/platform-tools).
- A USB cable.

## Build

### 1. Get the project

    git clone <address of this repository> foggy-cliff
    cd foggy-cliff
    mkdir device

### 2. Note your Edge's own addresses

Do this in Android, before you erase anything. The files in `device/` stay on your PC; git ignores them.

| File | What goes in | Where to find it |
|---|---|---|
| `device/wifi-address` | `aa:bb:cc:dd:ee:ff` | Settings > About: the **device** Wi-Fi MAC address, not the random one shown for a network |
| `device/bluetooth-address` | `aa:bb:cc:dd:ee:ff` | Settings > About: Bluetooth address |
| `device/serials` | `fastboot SERIAL` | the number `fastboot devices` shows in fastboot mode ([below](#fastboot-mode)); `adb devices` may show a different one |

### 3. Build everything

    tools/build.sh

This downloads and checks the original files, builds the kernel, and makes the system and boot images in `build/`. One step runs
a privileged Docker container, because it has to mount disk images; read [tools/build.sh](tools/build.sh) first if you want to know
exactly what it does. It ends with `BUILD DONE`. If something fails, fix it and run it again: finished downloads are kept.

After a change in `overlay/` or `branding/`, `tools/build.sh image` is enough.

## Install

**This erases everything on the Edge.** Copy off what you want to keep. Keep the battery above 50 % and the cable in the whole time.
Never run `fastboot flashing lock` or `fastboot erase` on the device.

### Fastboot mode

Power off, hold **Volume Down** and plug in the USB cable. From Android: `adb reboot bootloader`. If you land in Android recovery,
or in a screen titled "fastbootd", choose **Reboot to bootloader**: the commands below need the bootloader itself.

The Edge's bootloader freezes on PCs that use USB power saving. Run this once each time the PC has started, before using fastboot:

    echo 18d1:d00d:k | sudo tee /sys/module/usbcore/parameters/quirks

If it is frozen already: hold **Power** for about 15 seconds, then press it once.

### 1. Unlock the bootloader

Skip this if already unlocked. In Android, turn on Developer options (tap Settings > About > Build number seven times), then
**OEM unlocking** and **USB debugging**. Then:

    adb reboot bootloader
    fastboot flashing unlock

Confirm on the Edge. It erases itself. LineageOS's [guide for the Edge](https://wiki.lineageos.org/devices/nicole/install/) describes the same step.

### 2. Check the slots

The Edge has two sets of system partitions. Android has to be on slot A, because slot B is where SteamOS goes:

    fastboot getvar current-slot

**Only go on if it says `a`.** If it says `b`, installing would overwrite the Android you are using. Slot B also has to hold Razer's own
firmware, which any earlier Android update put there; an Edge that never had an update may lack it, and might then not start at all.
In both cases, installing Razer's full update once more should help, because it goes to the slot not in use:
start Android recovery, choose "Apply update from ADB", run `adb sideload downloads/stock-ota/ota.zip`, start Android, and check again.
We have not needed or tried that. The Edge this was made on had build 172 on slot A and 168 on slot B.

### 3. Start the installer

In fastboot mode:

    fastboot flash boot_b        build/boot/installer/boot.img
    fastboot flash vendor_boot_b build/boot/installer/vendor_boot.img
    fastboot flash dtbo_b        build/boot/installer/dtbo.img
    fastboot --set-active=b
    fastboot reboot

A small rescue Linux starts and shows text on the screen. On the PC, connect to it:

    tools/usb-net.sh

### 4. Write the system

    tools/install-userdata.sh

It refuses to start unless the partition is exactly the one it expects. It takes about 15 minutes, reads everything back, and must end with
`VERIFIED`. "Stalled" lines are fine: it restarts the USB network and sends that piece again.

### 5. Put in the SteamOS boot files

    python3 tools/edge-sh.py 'sync; reboot-mode bootloader' 8
    fastboot flash boot_b        build/boot/steamos/boot.img
    fastboot flash vendor_boot_b build/boot/steamos/vendor_boot.img
    fastboot flash dtbo_b        build/boot/steamos/dtbo.img

Stay in fastboot mode.

### 6. Confirm slot B

    tools/confirm-slot.sh

This starts SteamOS for the first time and marks slot B as working. Without it the bootloader goes back to Android after seven starts.
It changes the four blocks of the partition table that hold this mark, keeps a copy from before in `build/slot-confirm-*/`, and restarts the Edge.

### 7. Set up

Unplug the cable and go through the welcome pages: language, Wi-Fi, Steam sign-in. The Edge then makes its own settings within a minute or two
(full-width picture, sleep times, 120 fps, desktop look). Games get theirs when they are installed.

**For the camera**, SteamOS needs three more of its own packages. Put the Edge in fastboot mode, and with it connected to your Wi-Fi run:

    tools/dev-access.sh
    tools/deploy-edge.sh

The first gives the PC access over the cable until the next restart; the second installs the packages and checks every system file.
The same two commands put your own later changes in `overlay/` on the Edge.

## Back to Android

This deletes SteamOS and everything on it.

1. In fastboot mode, start the installer: the five commands from [step 3](#3-start-the-installer), then `tools/usb-net.sh`.
2. Clear the data partition. It must say `WIPED`:

       tools/wipe-userdata.sh --yes
       python3 tools/edge-sh.py 'sync; reboot-mode bootloader' 8

3. Put Android's own files back on slot B and switch to slot A:

       fastboot flash boot_b        downloads/stock-ota/images/boot.img
       fastboot flash vendor_boot_b downloads/stock-ota/images/vendor_boot.img
       fastboot flash dtbo_b        downloads/stock-ota/images/dtbo.img
       fastboot --set-active=a
       fastboot reboot

Android then starts with its welcome page, as new. [RECOVERY.md](RECOVERY.md) covers everything else: an Edge that does not start,
and how each part works and can be turned off.

## What is where

| | |
|---|---|
| `patches/` | Linux 7.3-rc6: the Edge port from nicole-linux, a touchscreen fix, a USB-C charging fix, the screen's refresh rates |
| `config/` | Kernel options, and checksums of files that are downloaded |
| `overlay/` | Files added to the system; `overlay/usr/lib/edge/first-run/` makes the settings after the first sign-in |
| `branding/` | Pictures, startup animation and colours, and the script that builds them |
| `src/` | The rescue system's start script and two small libraries |
| `docker/` | The containers everything is built in |
| `tools/` | Everything that runs on the PC |
| `debug-app/` | Remote debugging over Wi-Fi. Not part of the image; always visible while on; removable with a tap |
| `device/`, `backup/`, `downloads/`, `build/` | Yours or not ours to share: git ignores them |

Changing this project? Run `tools/check-release.sh` before you publish: it looks for private data and files that may not be shared.

## Credits and License

Foggy Cliff stands on two projects: nicole-linux for the kernel and most of the hardware support, and Zaviya, with the projects behind it, for the
SteamOS system. [Background](#background) lists our part. [CREDITS.md](CREDITS.md) names the files that are copied from or based on theirs.

This project is MIT licensed. Parts based on Zaviya and the Linux kernel stay GPL-2.0, as they came. [LICENSE](LICENSE) says what is what.
