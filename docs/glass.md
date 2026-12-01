# Google Glass

Google Glass Explorer Edition, rooted, on Google's final XE24 firmware, with GlassLink replacing MyGlass.

## Specifications

* Model: Glass Explorer Edition, XE-C revision (`glass_1`)
* Processor: TI OMAP4430, dual-core Cortex-A9
* RAM: 2 GB
* OS: Glass XE24 (Android 4.4.2), bootloader unlocked, Google's rooted boot image
* Bluetooth MAC and GlassLink pair code: see KeePassXC
* Wi-Fi: home network, address by DHCP

## Files

Everything used to set Glass up is in `/Storage/Files/Projects/Glass`:

| File | What it is |
| --- | --- |
| `signed-glass_1-img-5585826.zip` | Google's XE24 factory image, SHA-1 `46430bc827267796566f0a73d9b503059759561c` |
| `boot.img`, `system.img`, `recovery.img` | Unzipped from the factory image |
| `bootloader.img`, `xloader.img`, `fpga.img` | Unzipped too, never flashed |
| `rooted-boot.img` | Google's rooted XE24 boot image, SHA-1 `4e582d8db3cf2f21c3e74a73f76cb5796a2ac4d9` |
| `glasslink/` | GlassLink source at commit `1c8d3e3` |
| `glasslink-apks/` | GlassLink APKs built by its CI from that commit |
| `glass-wifi.sh` | Adds a Wi-Fi network to Glass over adb |

Google still serves the factory image from its
[Glass system downloads page](https://developers.google.com/glass/tools-downloads/system). Its link to the rooted
boot image returns 403; the copy here came from the Wayback Machine
(`web.archive.org/web/20250825073112id_/https://storage.googleapis.com/glass_gfw/glass_1-img-5585826/boot.img`),
whose digest matches Google's published SHA-1.

## Tools

All commands run on Odin inside `nix shell nixpkgs#android-tools`. Glass's adb and fastboot serial is
`0168376B0B005018`; pass `-s 0168376B0B005018` whenever a phone is plugged in too.

If a device is plugged in but `adb devices` lists nothing, the adb server has gone stale: `adb kill-server`, then
`adb devices` again.

## Entering fastboot

The display stays dark in fastboot. Check with `fastboot devices`, which should print the serial and
`Android Fastboot`.

- With debug mode on: `adb reboot bootloader`.
- Without it (for example stuck on the MyGlass screen): hold power 15 s to switch off. Hold the camera button,
  press power once, and keep holding the camera button for about 10 s. A recovery menu appears: tap the camera
  button once to reach "Reboot into fastboot", then hold it to select.

Leave fastboot with `fastboot reboot`, or hold power 15 s.

## Rooting from scratch

A stock Explorer Edition that never took the 2020 final update is stuck on a "download MyGlass" screen, because
the pairing service is gone. XE24 removes the Google account requirement.

1. Charge Glass fully; a flash that loses power can brick it.
2. Enter fastboot (without debug mode, as above).
3. Unlock the bootloader, which erases all data. The first run only warns; the second unlocks.
   ```
   fastboot oem unlock
   fastboot oem unlock
   ```
4. Flash stock XE24 from the unzipped factory image, then reboot:
   ```
   fastboot flash boot boot.img
   fastboot flash system system.img
   fastboot flash recovery recovery.img
   fastboot erase cache
   fastboot erase userdata
   fastboot reboot
   ```
   Every flash warns "skip copying … avb footer"; that is expected on a bootloader older than AVB. The first boot
   sits on the Glass logo for several minutes.
5. On Glass, Settings → Device info → Turn on debug, and accept the USB debugging prompt. `adb devices` should
   list Glass as `device`.
6. Flash the rooted boot image:
   ```
   adb reboot bootloader
   fastboot flash boot rooted-boot.img
   fastboot reboot
   ```
7. Check root: `adb root` reports adbd running as root, and `adb shell id` prints `uid=0(root)`.

Root is adb-only: there is no `su`, so apps on Glass cannot get root.

Never flash images older than XE10, which bricks a device on XE10 or later. Never run `fastboot oem lock` with the
rooted boot image in place. To unroot, flash the stock `boot.img` from fastboot.

## GlassLink

[GlassLink](https://github.com/drraccoony/glass-test) replaces MyGlass: an app on Glass and a companion on the
phone (Android 8 or later) mirror the phone's notifications to Glass over Bluetooth. It has no third-party
libraries; the phone app reaches the internet only for open-meteo.com weather, aviationweather.gov METARs and
recipe pages shared to it.

From `/Storage/Files/Projects/Glass`, with both devices plugged in:

```
GLASS_SERIAL=0168376B0B005018 bash glasslink/scripts/glasslink.sh install-glass-system "$PWD/glasslink-apks/glass/build/outputs/apk/debug/glass-debug.apk"
bash glasslink/scripts/glasslink.sh install-phone "$PWD/glasslink-apks/companion/build/outputs/apk/debug/companion-debug.apk"
```

`install-glass-system` uses adb root to put GlassLink in `/system/priv-app`, which lets it write notifications into
Glass's own timeline and lets the phone install add-ons. It also turns on mock locations so Glass apps get the
phone's location, and reboots Glass once. `uninstall-glass-system` reverses it.

Installing the phone app over adb avoids Android's "restricted settings" block on notification access. On the
phone, allow notification access and Bluetooth, enter Glass's Bluetooth address and pair code (both printed by the
script and shown on GlassLink's first card on Glass), and tap Save and connect. The phone reconnects by itself
after Glass reboots.

Add-ons (Weather, Now Playing, Airports, Navigation, Recipes) install from the phone app's Apps tab.

## Wi-Fi

Glass used to join Wi-Fi from a QR code generated by MyGlass. With root, add the network over adb instead:

```
nix shell nixpkgs#android-tools nixpkgs#wpa_supplicant -c bash /Storage/Files/Projects/Glass/glass-wifi.sh
```

It prompts for the SSID and password, derives the WPA key on Odin so the plain password never reaches Glass,
backs up Glass's config to `/data/local/tmp/wpa_supplicant.conf.bak`, appends the network to
`/data/misc/wifi/wpa_supplicant.conf`, restarts Wi-Fi and prints Glass's address once it connects. It handles
WPA/WPA2-PSK only; Android 4.4 cannot join WPA3-only networks. Running it twice for one network adds a duplicate
entry.

## Installing apps

Apps must support Android 4.4 (API 19); newer ones fail with `INSTALL_FAILED_OLDER_SDK`.

```
adb -s 0168376B0B005018 install app.apk
adb -s 0168376B0B005018 uninstall <package>
```

Glassware appears in the "ok glass" menu. A phone app has no launcher entry; start it from Odin with
`adb -s 0168376B0B005018 shell monkey -p <package> 1`.

## Other operating systems

None is usable day to day. postmarketOS had a downstream-kernel port, now archived and unable to run on current
postmarketOS. [OpenMyGlass](https://github.com/OpenMyGlass) has a debloated XE24 ROM, an AOSP device tree and a
mainline Linux port for the XE-C, all early work; the mainline port had no working display as of 2026-12-01.
