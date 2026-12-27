# Recovery and reference

Installing is in [README.md](README.md). This is for when something goes wrong, and for how each part works and can be turned off.

Slot **A** = original Android (never modified). Slot **B** = SteamOS.
Commands run on the PC from this folder. Fastboot mode: power off, hold **Volume Down** while plugging in USB.
Forced power-off: hold **Power** for about 13 seconds.

Before using fastboot, once each time the PC has started (or the Edge's bootloader freezes):

    echo 18d1:d00d:k | sudo tee /sys/module/usbcore/parameters/quirks

If it is frozen already: hold **Power** about 15 s, then press it once.

## SteamOS does not start any more
Slot B is marked as confirmed, so the Edge will **not** fall back to Android by itself. Enter fastboot mode, then either
go back to Android (below) or put the working SteamOS boot files back:

    fastboot flash boot_b        build/boot/steamos/boot.img
    fastboot flash vendor_boot_b build/boot/steamos/vendor_boot.img
    fastboot flash dtbo_b        build/boot/steamos/dtbo.img
    fastboot reboot

`build/boot/installer/` holds a small rescue Linux (same three files); with it running, `tools/install-userdata.sh`
reinstalls SteamOS from scratch (**erases everything on it**). Use a freshly built image, so it has all of `overlay/`.

## Working on a running SteamOS over USB
SteamOS on the Edge accepts no login from a PC. For temporary access put it in fastboot mode and run `tools/dev-access.sh`: the
bootloader starts `steamos-access` once, without writing it, and until the next restart `tools/ssh-edge.sh 'command'` runs a
command as root, `tools/deploy-edge.sh` updates the system and `tools/flash-b.sh steamos` rewrites slot B's boot files with a
read-back check. While it runs, anyone on the USB cable has root.

**Controller in Desktop Mode:** Steam has no desktop layout for the Kishi, so
`/usr/lib/edge/first-run/apply.py` makes `edge_desktop_generic.vdf` from Steam's Xbox layout in `controller_base/templates/` and selects it under `413080` in
`configset_controller_generic.vdf`; `localconfig.vdf` turns on Steam Input for generic and Xbox pads. The previous versions
of both files are next to them as `*.edge-backup`. If a Steam update removes the layout, delete `controller*` in `~/.local/share/foggy-cliff/set` and restart the Edge.

## Heat and battery protection (on the Edge, `/usr/lib/edge/guard`)
The kernel eases the CPU and GPU off from 80-82 C. The guard adds fixed lower limits from 88 C chip or 41 C battery, lower
again from 92 C or 43 C. Powers off at 95 C chip or 45 C battery (10 s), or 3.45 V while draining (15 s).
Log: `journalctl -u edge-guard`. Power and charging history: `/var/log/edge-power.csv`. SteamOS system updates are off (`/usr/lib/edge/no-os-updates`): they are for other devices.

## Back to Android
The full way, with an empty data partition, is in [README.md](README.md#back-to-android). To only switch: `fastboot --set-active=a`, then
`fastboot reboot`. Android cannot use the data partition while SteamOS is on it, and will offer to erase it.

## If Android itself is damaged
`downloads/stock-ota/ota.zip` is Razer's full signed OTA for this build (172): sideload it from Android recovery
with `adb sideload downloads/stock-ota/ota.zip`. Its partition images are in `downloads/stock-ota/images/`.

It is also on [Google's server](https://android.googleapis.com/packages/ota-api/package/07926a5297a8b020424230d5486ef452f666647f.zip),
sha256 `b442f2e3cd838c6a8c553c3c273dcca743975edfb0d7bc98c2ff69d859ed1c54`.

## Raw backup (optional)
SteamOS never writes to the parts of the storage that cannot be downloaded again, such as the calibration. For a copy anyway, after unlocking
and before installing:

1. Patch `downloads/stock-ota/images/boot.img` with the [Magisk](https://github.com/topjohnwu/Magisk/releases) app in Android, and copy the result to the PC.
2. In fastboot mode: `fastboot boot magisk_patched-….img`. This starts a rooted Android once and installs nothing.
3. Add a line `adb SERIAL` (from `adb devices`) to `device/serials`, allow root for the shell in Magisk, and run `tools/backup.sh`.

The files in `backup/raw/` are private: they hold your Edge's serial numbers and calibration.

| File | Contents |
|---|---|
| sda-head-gpt-persist-misc-frp | start of sda: partition table, persist (calibration), misc, keystore, frp |
| super | Android's system partitions |
| sda-vbmeta-metadata | vbmeta_system_a/b and metadata |
| sda-tail-gpt | end of sda: the second copy of the partition table |
| sdb, sdc | bootloader (xbl) A and B |
| sdd, sdf | cdt/ddr and fsc |
| sde | all firmware partitions |

**Never** run `fastboot flashing lock` or `fastboot erase` on this device.

## Game fixes
- **Exit a game without a controller:** hold both volume buttons about half a second (Game Mode only) for the Steam menu; again opens the quick menu, once more closes it. Service `edge-menu-buttons` takes over the two buttons and passes normal presses on; `systemctl disable --now edge-menu-buttons` gives them back.
- **Hack 'n' Slash controller:** launch option `/usr/lib/edge/pad32 %command%`, which also loads `/usr/lib/edge/i386/libedge-input32.so` (source `src/input32/input32.c`). Undo: clear the launch option. May help other old 32-bit Linux games.
- **Squirrel with a Gun:** launch option `-dx11`; low graphics in the `[SystemSettings]` part of its `Engine.ini` (copy: `squirrel-engine.ini` in `/usr/lib/edge/first-run`), which wins over the game's own quality menu. Undo: delete that part. Next to it: `Engine.ini.edge-backup`, and `SaveGames.edge-backup` one folder up.
- **Wi-Fi after a restart:** the adapter's built-in address changes every boot, so `NetworkManager.service.d/10-edge-wifi.conf` removes `mac-address=` from saved networks.
- **Kishi:** `/usr/lib/edge/usb-role` waits 4 s before leaving USB host mode.
- **PC port stuck** (PC still lists the Edge after unplugging): use another USB port; restart the PC to clear it.
- **USB network stuck** (PC sees the Edge, but no ping, carrier 0): unplug and replug the cable, then run `tools/usb-net.sh`.

## Remote debug app (temporary)
Encrypted SSH over Wi-Fi, port 2222, for one PC only, with its own key (`device/debug_key`). A red "REMOTE DEBUG ON"
sign shows on Steam's screens and menus while it is on, and a notification in Desktop Mode. It is not part of the system image.
- **Remove it:** tap the sign, then Uninstall. Or `edge-debug uninstall` on the Edge, or `tools/edge-debug.sh uninstall` on the PC.
- **PC side:** `tools/edge-debug.sh install | on | off | status | logs`. `tools/ssh-edge.sh` uses it by itself when the cable does not answer.
- If the PC's or the Edge's network address changes, run `tools/edge-debug.sh install` again over the cable.

## The Foggy Cliff look
Everything is made from two pictures: `branding/art/logo-scene.png` and `branding/art/wallpaper.png`. After changing them run
`branding/install.sh`, then `tools/deploy-edge.sh`, and restart. Zaviya's internal file names stay, its scripts refer to them.
- **Startup picture:** `branding/splash/foggy-splash.c`: on the panel early in the boot (`zaviya-splash.service`), then as a window in Game Mode until Steam is there (`foggy-cliff-window.service`).
  An early version froze one start by taking the screen too soon; it now waits. If a start ever freezes there, the Edge restarts itself after about 4 minutes. Off: `systemctl mask zaviya-splash`.
- **Steam's colours:** `/usr/lib/edge/steam-theme` changes Steam's style files at each Steam start. Off: `mkdir -p /etc/foggy-cliff; touch /etc/foggy-cliff/no-steam-theme`, then restart. The originals are in `~/.local/share/foggy-cliff/steam-css`.
- **Desktop colours:** scheme "Foggy Cliff" in System Settings; `kdeglobals.edge-backup` has the previous settings.

## Desktop Mode helpers

- **Keyboard and menus:** `/usr/lib/edge/keyboard-menus` closes the on-screen keyboard when a menu is tapped in VS Code and similar apps; tap the menu again to open it. Off: `systemctl --user mask --now edge-keyboard-menus`.
- **System Settings:** opens without the on-screen keyboard. `/usr/local/bin/systemsettings` loads a small library that stops the search box taking the focus at start (`src/settings-focus/`). Off: delete that script.
- **Title bars:** a spacer at each end keeps the window buttons out of the rounded corners (`ButtonsOnLeft`/`ButtonsOnRight` in `~/.config/kwinrc`, also in System Settings under window decorations). Apps that draw their own title bar (VS Code, some browsers) get an 18-pixel filled margin at each side from the KWin script `foggy-corner-margin` while maximized, except while the keyboard is open. Off: System Settings, KWin Scripts, "Rounded corner margins". The earlier file is `kwinrc.edge-backup`.

## Camera
SteamOS's own packages `libcamera`, `libcamera-ipa` and `pipewire-libcamera`, plus nicole-linux's tuning file `/usr/share/libcamera/ipa/simple/hi556.yaml`.
`tools/deploy-edge.sh` installs them, from `downloads/camera-packages/` if you kept copies there. Off: `pacman -R pipewire-libcamera libcamera libcamera-ipa`.
Chromium needs `--enable-features=WebRtcPipeWireCamera` in `~/.var/app/org.chromium.Chromium/config/chromium-flags.conf`; `/usr/lib/edge/first-run/apply.py` adds it once Chromium has been started.
The camera runs in WirePlumber's second instance, `wireplumber@video-capture`, set up by `/etc/wireplumber/wireplumber.conf.d/91-edge-camera.conf`: in the main one it did not load at start, and apps got no picture.

## Settings the Edge makes itself
`edge-first-run` makes each setting once, after the first Steam sign-in and when a game is installed, and never touches it again,
so what you change stays. To have one made again, delete its file in `~/.local/share/foggy-cliff/set`. What it did: `journalctl -u edge-first-run`.

## Welcome tour
The tour after the first sign-in is Steam's. `/usr/lib/steamos/sm8550-patch-steamui` puts our pages in its place before Steam
starts (English; other languages keep Steam's pages with the names and buttons corrected). If a Steam update changes that
code, Steam's own tour shows again. To see it again: quick menu > Help > Replay Guided Tour.

## Device name
Bluetooth, the network and Steam show "Razer Edge" (`razer-edge`), set once by `/usr/lib/edge/device-name`. Change it: `hostnamectl set-hostname "My Edge"`, then restart.

## Steam on the whole screen
Steam draws at most 1920x1080 on a screen it takes for an external one. `/usr/lib/edge/first-run/apply.py` turns on Steam's own setting "Enable Native Resolution on External Displays" (needs Game Mode, after signing in). Off: the same setting in Steam, then restart. Games then start at 2400x1080; a lower resolution per game is in the game's properties.

## Foggy Cliff Control
A panel in Game Mode's quick menu (Decky) for sleep, screen, speed and fan, and the volume-button menu, and a page in Desktop Mode's System Settings, near the top, for speed and fan, the volume-button menu, charger, temperatures and device information (processor, memory, storage). Both ask `/usr/lib/edge/control` (root, through `edge-control.socket`, only for the steamos user), which accepts a fixed list of settings and values; the heat guard stays above all of it. The frame rate is Steam's own limit, and the screen follows it only while a game is open (60 fps runs at 120 Hz); Steam's menus stay at 144 Hz. `/usr/lib/edge/first-run/apply.py` sets 120 once: at 144 light games drop to about 70 fps. Steam's settings changed while Steam does not answer wait in `/var/lib/foggy-cliff/control.json`.
The panel lives in `/usr/lib/edge/control-panel`; `install-panel` copies it to `~/homebrew/plugins` before Decky starts, and removes Zaviya Control (it has an installer that erases data). The System Settings page is a small plugin, built from `/usr/lib/edge/settings-page` by its `build` script, on the Edge or while making the image. Problems: `journalctl -u 'edge-control@*' -u plugin_loader`.

## Sleep when idle
Game Mode: 15 minutes on battery (Steam's default), 10 minutes while charging and no screensaver (`/usr/lib/edge/first-run/apply.py`). Change it in Steam's settings or Foggy Cliff Control.
Desktop Mode: 15 minutes on battery, 10 while charging, 5 when nearly empty (`/usr/lib/edge/first-run/apply.py`, once); change it in System Settings, Energy Saving. The screen does not switch off by itself without sleeping: Zaviya found it may stay dark after that. After waking, Desktop Mode may not sleep by itself again until it is touched.
Sleep is Zaviya's standby, not a kernel sleep: only the power button ends it (or `pkill -USR1 -f konkr/konkr-standby`).

## Refresh rates
`patches/0004…` makes the screen driver offer 60, 90, 120 and 144 Hz with Razer's own settings for each (same clock and voltages). It is built into the kernel, so undoing it means flashing the earlier `boot` image to slot B.

## The build, step by step
`tools/build.sh` runs all of this:

1. `tools/prepare.sh all`: containers, downloads, sources, firmware out of Razer's update, startup ramdisks, and the kernel
   (Linux v7.3-rc6 + `patches/000*.patch`, options in `config/steamos-edge.config`). Each step can also be run alone.
2. `branding/install.sh`: pictures, animation and colours, into `build/overlay/`.
3. `tools/make-base.sh`: Zaviya 1.5 as one partition. `tools/apply-edge.sh`: adds kernel modules, firmware, `overlay/` and `build/overlay/`.
   Both run in a privileged container.
4. `tools/mkboot.sh installer` and `tools/mkboot.sh steamos`: the boot images.
