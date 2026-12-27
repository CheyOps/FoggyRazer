# Credits

Foggy Cliff builds on the works of 
[Zaviya](https://github.com/hashtagbasit/Zaviya) and [nicole-linux](https://github.com/aktundoruk/nicole-linux).

| Project | Used for | License |
|---|---|---|
| [nicole-linux](https://github.com/aktundoruk/nicole-linux) by Doruk Aktun | Kernel port for the Razer Edge (`patches/0001…`, `patches/razer.config`), fan control, sound profile, Wi-Fi sleep fix, small rescue system | Kernel: GPL-2.0-only. Scripts: MIT |
| [Zaviya](https://github.com/hashtagbasit/Zaviya) by hashtagbasit | The SteamOS image this starts from, and the changed files below | GPL-2.0 |
| [SteamOS-ARM-SM8550](https://github.com/MaSieS4Fun/SteamOS-ARM-SM8550) by MaSi | What Zaviya is built on | GPL-2.0 |
| [Linux](https://kernel.org) | Kernel 7.3-rc6 | GPL-2.0-only |

Zaviya's own [credits](https://github.com/hashtagbasit/Zaviya/blob/main/CREDITS.md) list many more projects (ROCKNIX, ArmadaOS, Decky and others).

## Modified for Foggy Cliff

| File | From | What changed |
|---|---|---|
| `branding/splash/foggy-splash.c` | Zaviya, `zaviya-splash.c` | Display code kept; new picture, animation, window and movie code |
| `branding/os-release-version` | Zaviya | Rewritten: name and version |
| `overlay/usr/lib/steamos/sm8550-patch-steamui` | Zaviya | Names, menu colours, our own welcome tour, starts our first-run settings |
| `overlay/usr/lib/steamos-arm/steamos-arm-logs-gui` | Zaviya | Name |
| `overlay/usr/bin/steamos-update` | Zaviya | No system updates on the Edge |
| `overlay/usr/lib/konkr/konkrd` | Zaviya | Keeps to the Edge's heat limits, less work in standby |
| `overlay/usr/share/applications/*.desktop` | Zaviya | Hidden: tools for other devices |
| `overlay/usr/bin/nicole-fan`, `nicole-fan.service` | nicole-linux | Less work, quieter standby |
| `overlay/usr/lib/systemd/system-sleep/edge-wifi` | nicole-linux, `nicole-uyku` | Only the Wi-Fi part |
| `overlay/usr/lib/systemd/sleep.conf.d/nicole-uyku.conf` | nicole-linux | Unchanged |
| `overlay/usr/lib/edge/usb-role`, `90-edge-usb-role.rules` | nicole-linux, `nicole-usb-rol` | Waits before leaving USB host mode |
| `overlay/usr/lib/udev/rules.d/73-edge-haptics.rules` | nicole-linux, `nicole-titresim.rules` | Unchanged |
| `config/steamos-edge.config` | nicole-linux, `razer.config` | Options SteamOS needs |
| `overlay/etc/systemd/system/home.mount` | Zaviya | Comment only |
| `overlay/usr/share/libcamera/ipa/simple/hi556.yaml` | nicole-linux (CC0) | Unchanged |
| `overlay/usr/share/alsa/ucm2/Razer/nicole/` | nicole-linux | Paths and small fixes |
| `src/initramfs/` | nicole-linux, `mkinitramfs-mini.sh` | Added a heat cutoff |
| `patches/0002…` | Changes a driver from nicole-linux | Recovers the touchscreen after a lockup |
| `patches/0003…` | Changes a driver from nicole-linux | Lets a charger behind a gamepad take over the power supply |
| `patches/0004…` | Changes a driver from nicole-linux | 60, 90, 120 and 144 Hz |

## Downloaded while building, not included

These belong to their owners, so the scripts fetch them from where they are published.

| What | From |
|---|---|
| SteamOS image for ARM, with the Steam client | [Zaviya 1.5](https://github.com/hashtagbasit/Zaviya/releases/tag/v1.5) |
| Firmware by Razer and Qualcomm | [Razer's Android update](https://android.googleapis.com/packages/ota-api/package/07926a5297a8b020424230d5486ef452f666647f.zip), build 172 |
| Bluetooth firmware | [linux-firmware](https://gitlab.com/kernel-firmware/linux-firmware) |
| Shell for the rescue system | [BusyBox](https://busybox.net), GPL-2.0 |
| Tool that unpacks Razer's update | [payload-dumper-go](https://github.com/ssut/payload-dumper-go) by ssut, Apache-2.0 |
