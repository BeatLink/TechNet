# Thor — PinePhone

| | |
| --- | --- |
| Device | Pine64 PinePhone (1.2), Allwinner A64 |
| Platform | `aarch64-linux` |
| Modules | [`nix/1-hosts/Thor`](../nix/1-hosts/Thor) |
| Root disk | eMMC, `mmc-ASTCXX_0xd1002721` |
| Address | `thor.technet`, `10.100.100.4` over WireGuard |

Thor runs the common configuration plus a phone-specific layer: the modem and
SMS stack in [`apps/mobile`](../nix/5-modules/apps/mobile), display and sensor
setup, and NetworkManager profiles for WiFi and the WireGuard tunnel.

The mobile-nixos device import in
[`pinephone.nix`](../nix/4-platforms/devices/pinephone/pinephone.nix)
is commented out; only its firmware package is used. Thor boots via Tow-Boot,
which provides UEFI, so the bootloader is systemd-boot rather than extlinux.

The kernel is megi's tree, built by nixpkgs' `linuxManualConfig` from source,
config and patches borrowed out of mobile-nixos' device directory —
see [`pinephone.nix`](../nix/4-platforms/devices/pinephone/pinephone.nix) for why its own
`kernel-builder` cannot be used. The short version: that builder deletes the
kernel build tree, and ZFS is an out-of-tree module.

## Shell

Thor has two shells installed, from [`shell.nix`](../nix/5-modules/mobile/shell.nix): X-DE, which is river on the
Mali-400 through Lima with X-DE's window manager and session in it, from X-DE's flake module, and Phosh.
`technet.phone.shell` picks the one started at boot, X-DE unless Thor's host file says `"phosh"`. Starting either by
hand stops the other, so `sudo systemctl start phosh` falls back to Phosh and `sudo systemctl start x-de` returns to
X-DE, without a deploy; the next boot takes the configured shell again. X-DE's unit restarts river whenever it ends, as
right after Phosh lets go of the screen.

X-DE does not have all of Phosh's features yet; X-DE's `docs/phosh-features.md` lists them and which are still
missing. Not in X-DE yet: the on-screen keyboard, a PIN lock screen, calls in the status bar, and polkit and network
prompts. The keyboard case and SSH cover these meanwhile. X-DE has no idle handling yet, so while it runs, swayidle
turns the screen off after two minutes and suspends after five. When X-DE is the boot shell, logind's idle action is
off, since X-DE's session sets no idle hint.

The session logs to the journal: `journalctl -u x-de`, and river to the user journal, `journalctl --user -t river`.
Keep river at its `warning` log level: at `debug` it logs every frame, which floods the journal and slows the phone
enough to change what is being looked at. For a one-off debug run, a runtime drop-in under
`/run/systemd/system/x-de.service.d/` goes away at the next boot.

## Serial console

The PinePhone's 3.5 mm jack doubles as a UART console. **DIP switch 6** under the
back cover selects which: off = serial, on = headphones.

**115200 8N1, no flow control.** Confirmed against a live Tow-Boot boot with the
official Pine64 TRRS console cable (a CH340, `1a86:7523`, enumerating as
`/dev/ttyUSB0`).

```sh
nix-shell -p picocom --run 'picocom -b 115200 /dev/ttyUSB0'
```

`beatlink` is in `dialout`, so no `sudo` is needed.

Only one process may read the port at a time. Two readers — minicom and a second
capture, say — each receive part of the byte stream, which looks exactly like a
wrong baud rate: structured, repeating, but unreadable. If output is garbled,
check for a second reader before touching the baud rate.

U-Boot and the kernel stay at 115200, but `serial-getty@ttyS0` steps down
through 57600, 38400 and 9600 on line noise, so probe each rate with a CR before
concluding the line is dead. A logged-in shell goes back to 115200 with
`stty 115200; exec bash --norc --noprofile`. Thor stops answering on serial while
it is suspended.

The adapter re-enumerates whenever the USB bus resets, which kills whatever is
attached to it. Watching the stable `by-id` path and reattaching in a loop
survives that:

```sh
while true; do
    [ -e /dev/serial/by-id/usb-1a86_USB_Serial-if00-port0 ] &&
        picocom -b 115200 /dev/serial/by-id/usb-1a86_USB_Serial-if00-port0
    sleep 2
done
```

## Installing

Thor cannot be installed with `nixos-anywhere`, which needs a running system it
can SSH into and `kexec` from. Neither environment available on a PinePhone can
do both:

| | network | kexec | nix |
| --- | --- | --- | --- |
| postmarketOS | yes | **no** — `kexec_load` returns `ENOSYS` | no |
| generic NixOS aarch64 installer | **no** — no PinePhone platform support | yes | yes |

The generic installer has no usable interface at all: the USB gadget cannot
attach (`usb_phy_generic` fails to bind a VBUS regulator, and there is no
`anx7688` driver for the USB-C controller), and WiFi never enumerates because
`pwrseq_simple` fails with `reset control not ready`, so the chip is never
brought out of reset.

So Thor is installed from Odin over USB mass storage instead, with
`install/install-local`.

### 1. Boot Thor into Tow-Boot's USB mass storage mode

Hold **volume up** during boot. The firmware drives USB from U-Boot's own stack,
so none of the Linux driver gaps above apply. On the stock Tow-Boot build this
reaches a menu; on the build described under [firmware](#firmware-and-the-boot-menu)
it enters mass storage directly. If volume up does not get there, take the
firmware prompt over [serial](#serial-console) and run `ums 0 mmc 1`: mmc 1 is
the eMMC, mmc 0 the SD card and mmc 2 the SDIO Wi-Fi.

### 2. Connect Thor to Odin and identify the disk

Use a USB-C **data** cable, directly — not through a dock, which can put the
phone's port into host mode.

```sh
lsblk -o NAME,SIZE,TYPE,MODEL
```

The eMMC appears as a ~29G disk with model `UMS disk 0`. Confirm the path before
continuing: it is a local disk, so a wrong path destroys Odin's data.

### 3. Run the install

```sh
nixtool run install/install-local --host Thor --target-disk /dev/sdX
```

The passphrase and both host keys come from `secrets/admin/nixtool.yaml` via
sops; nothing is typed. The command partitions with disko, seeds
`/persistent/etc/ssh` so Thor boots with the identity sops expects, runs
`nixos-install`, then unmounts and exports the pool.

`install-local` applies two `lib.mkForce` overrides through `extendModules`, both
**for the partitioning step only**. The system that gets installed is built from
the unmodified configuration, and `/boot` resolves to
`/dev/disk/by-partlabel/…`, so nothing about Odin is ever baked in and the repo
needs no temporary edit.

- **The device**, because Thor's config names the eMMC by its own `by-id` path,
  which is not where it appears while attached to Odin.
- **`nixpkgs.hostPlatform`**, because the partitioning runs on Odin. Built from
  Thor's own platform, the disko script carries *aarch64* binaries; an emulated
  `zpool` issues ioctls to Odin's x86_64 ZFS module across an ABI it does not
  match and aborts with `uncaught target signal 6`. The layout itself is
  architecture-independent, so only the tools change.

### 4. After first boot

Clevis can stay enabled through the install: a LUKS container carries its tang
binding in its own header, so nothing is read at build time and nothing has to
exist before the first boot. Until the binding is written the phone prompts on
the console and boots on the typed passphrase. Once Thor boots:

```sh
rebind-clevis Thor                        # on Odin, from the TechNet checkout; binds both containers
```

From the next boot on, clevis-luks-askpass answers the prompts from those
bindings whenever tang is reachable, and typing once still unlocks both.

### Troubleshooting

**`keylocation may only be set on encryption roots`** — a pool of the same name
already exists on the disk and is imported, so disko tried to adapt it rather
than replace it. Destroy it and wipe the disk first. Name the pool explicitly;
never `zpool destroy -a` or `export -a`, since Odin's own pools are imported:

```sh
sudo zpool destroy -f root-pool-Thor
sudo wipefs -a /dev/sdX
```

**`uncaught target signal 6 (Aborted)` from `zpool`** — the disko script was
built for Thor's architecture and is running under emulation. `install-local`
forces `nixpkgs.hostPlatform` to the host's own system to avoid this; a
hand-rolled `nix build` of `diskoScript` will hit it.

## Firmware and the boot menu

Thor's firmware is built from
[BeatLink/Tow-Boot](https://github.com/BeatLink/Tow-Boot), branch
`rock64-pinephone-fixes`, which carries the panel and button series in its own
U-Boot tree — Tow-Boot's patch set ported from 2023.07 to 2026.04.
[Tow-Boot](tow-boot.md) covers the fork, its branches, and the build and deploy
procedures.

The A64 boot ROM prefers the SD card, so a card carrying firmware always wins
over what is installed in the eMMC boot partition (`/dev/mmcblk2boot0`).

### Why the screen used to stay dark until Plymouth

Tow-Boot's own PinePhone build is *blind* by design — its board file sets
`phone-ux.blind = true`, and its README states there is no display output for
this device. That is not a configuration choice: no U-Boot release can drive
this panel. `drivers/video/sunxi/` has the display engine, HDMI and a parallel
LCD path, but no MIPI-DSI host at all, and the PinePhone's Xingbangda XBD599 is
DSI. So the firmware signalled with LEDs and the vibrator, and systemd-boot,
which draws on the UEFI console, only ever appeared over the serial console.

### What the fork adds

| | |
| --- | --- |
| `sunxi_mipi_dsi.c` | sun6i DSI host, ported from Linux by way of [pdscomp/u-boot-cc2](https://github.com/pdscomp/u-boot-cc2) |
| `sunxi_lcd.c` | TCON0 in DSI mode: PLL_MIPI at four times the pixel clock, the 8080 CPU interface |
| `panel-xingbangda-xbd599.c` | the panel itself, init sequence from Linux `panel-sitronix-st7703.c` |
| `axp_regulator.c` | the AXP803 GPIO LDOs, which feed the panel and backlight |
| `button-sun4i-lradc.c`, `button-axp-pek.c` | the volume keys and the power key, as a keyboard |
| `pinephone_kbd.c` | the keyboard case, polled over the pogo-pin I2C bus |

Once a framebuffer exists, U-Boot puts `vidconsole` on `stdout` and hands the
framebuffer to EFI as a GOP, so systemd-boot renders on the panel with no
further work. The buttons reach it as arrow keys and enter:

| Button | Key |
| --- | --- |
| Volume up | ↑ |
| Volume down | ↓ |
| Power | Enter |

The mapping comes from `u-boot,code` in a U-Boot-only device tree overlay, which
the drivers prefer over `linux,code`, so the volume keys stay volume keys under
Linux.

The keyboard case works in the menu too, as long as it is attached at power-on:
the firmware powers the case from the phone's 5V boost (PD8), finds its MCU at
0x15 on TWI2, and registers it only if it answers, so a phone out of its case
boots as before. The arrow keys are on the Fn layer, the same as under Linux.

With the case attached the firmware also turns its console a quarter turn
clockwise, and adds `rotation = <90>` to the panel node of the device tree it
hands the kernel. The DRM panel orientation that produces is what Plymouth, the
console prompt and phoc follow, so a phone that boots docked comes up in
landscape end to end; out of the case nothing is added and it boots portrait.

One build carries all of it: the panel, the buttons, the Tow-Boot menu, and the
LED and vibrator UX. That is possible because the fork keeps Tow-Boot's own
U-Boot patch set ported forward to 2026.04, instead of having to choose between
an old tree that has the phone UX and a current release the display patches
apply to. Holding **volume up** at power-on enters USB mass storage mode, which
is what the install above depends on.

### Testing a new firmware safely

Never write a new build to the eMMC first. The boot ROM prefers the SD card, so
put it there instead and pull the card to fall back:

```sh
nix-build nix/1-hosts/Thor/firmware.nix -A pine64-pinephoneA64   # personal overrides included
sudo dd if=result/binaries/Tow-Boot.noenv.bin of=/dev/sdX bs=1024 seek=8 conv=fsync
```

`seek=8` is 8 KiB in, where the boot ROM looks. **Only that region** — Thor's SD
card carries `data-pool-Thor` in its second partition, so writing the whole
`shared.disk-image.img` destroys it.

Watch the serial console during the first boot. Nothing about the display path
runs in the SPL, so a failure there still reaches U-Boot's prompt over UART.

Once a build is trusted, install it to the eMMC boot partition from Thor itself:

```sh
echo 0 | sudo tee /sys/block/mmcblk2boot0/force_ro
sudo dd if=Tow-Boot.noenv.bin of=/dev/mmcblk2boot0 bs=1024 seek=8 conv=fsync
```

### Verified on hardware

The series went through seven silicon-found bugs before the panel lit: a
device-tree address read that fused the D-PHY's address and size cells, a
DCS bounce buffer too small for the longest init command, D-PHY timing
writes landing in DSI registers, an uninterpolated backlight table driving
196% duty, the panel's PMIC rails, the missing `s_pwm` pinmux on PL10, and
a pipeline left streaming that the kernel's driver refused to attach to.
All are fixed in the patch series; U-Boot and systemd-boot render on the
panel, the buttons drive the menu, and Linux takes the display over
cleanly at handoff.

The serial console still matters for firmware work: `thor-serial.sh` in the
Pinephone project folder keeps a picocom session in tmux, and U-Boot's
prompt over UART is the only way in when the panel is dark.

## Sleep

The A64 has a real suspend-to-RAM state, not just s2idle. Tow-Boot ships crust
as the SCP firmware, so the ARISC coprocessor holds DRAM in self-refresh while
the main cluster is powered down, and the kernel offers both states:

```console
$ cat /sys/power/mem_sleep
s2idle [deep]
```

`deep` is already selected, and a forced `rtcwake -m mem` suspends and resumes
cleanly with the network back on its own. None of the capability needed fixing.

What was broken was that **nothing ever asked for it**. The kernel's own counter
is the quickest way to see that:

```console
$ cat /sys/power/suspend_stats/success /sys/power/suspend_stats/fail
0
0
```

Zero successes *and* zero failures after hours of uptime means no suspend was
ever attempted, which rules out wakelocks and device drivers before looking at
any of them.

### gsd-power cannot do it

The obvious mechanism is gnome-settings-daemon's `sleep-inactive-*` timeouts,
and they are wrong to reach for here — gsd-power's idle timer never starts,
because gnome-session never gets an idle monitor under phosh:

```
gnome-session-service: Failed to acquire idle monitor proxy:
  GDBus.Error:org.freedesktop.DBus.Error.NoReply: Remote peer disconnected
```

`org.gnome.Mutter.IdleMonitor GetIdletime` answers `Not supported` on this
session, so no value of `sleep-inactive-battery-timeout` would ever have fired.
Setting those keys looks like a fix and is inert.

What *does* work is the logind session idle hint, which phosh sets, so
[`sleep.nix`](../nix/4-platforms/devices/pinephone/sleep.nix) drives suspend from logind:

```
IdleAction=suspend
IdleActionSec=5min
```

An SSH or serial session is a session too, and its own idle time gates this, so
a silent long job still wants `systemd-inhibit --what=sleep` — a closure copy
cut off mid-way surfaces as `Broken pipe` rather than as a sleeping phone. Hold
the inhibitor in a transient unit, since one backgrounded inside an `ssh` command
dies with the connection:

```sh
systemd-run --user --unit=deploy-inhibit systemd-inhibit --what=idle:sleep --mode=block sleep 7200
```

`ssh thor` failing with "No route to host" means Thor is asleep. X-Nix sends a
Wake-on-WLAN magic packet before every job on it (`wake_on_lan` in
[`x-nix.nix`](../nix/5-modules/services/x-nix.nix)); by hand, send
one to its Wi-Fi MAC with `nix run nixpkgs#wakeonlan`. If the LAN path still
fails, check Thor's handshake on Heimdall with `wg show` and use its WireGuard
address.

The wake filter is `wifi-wake-filter` in `sleep.nix`. WireGuard cannot be a wake
path: Heimdall retries a handshake to a sleeping peer every 5 s, which woke the
phone within seconds. `wowlan_last_wake_reason` 0x23 means a pattern matched.
Plain `rtcwake -m mem` bypasses `sleep.target` and the filter, so test the real
path with `rtcwake -m no -s N` and then `systemctl suspend`.

### Caffeine is a trap

Phosh's caffeine quick setting takes a GNOME session inhibitor covering idle and
suspend together, which holds the session idle hint low and so blocks the
suspend above:

```console
$ busctl --user call org.gnome.SessionManager /org/gnome/SessionManager \
    org.gnome.SessionManager IsInhibited u 8
b true
```

`GetInhibitors` names it — appid `mobi.phosh.Shell`, reason `Phosh on caffeine`,
flags 12, which is 4 (suspend) plus 8 (idle).

The trap is the interval. The plugin's stock `intervals` are
`[120, 300, 900, 4294967295]` with `selected-index` defaulting to **3**, and that
last entry is not a duration — it is forever. Tapping the toggle once with the
default selection stops the phone sleeping until phosh restarts, with nothing on
screen to say so. `sleep.nix` replaces the list with `[300, 900, 1800, 3600]` and
selects 900s, so every option expires on its own. The on/off state itself lives
only in the running shell — there is no key for it in the schema — so
`systemctl restart phosh` clears it. It has been found back on after a reboot
even so, which is the reason the intervals matter: the toggle cannot be relied
on to be off, only to expire.

With it off, the whole path works. logind says so in as many words:

```
systemd-logind: System idle. Will suspend now.
systemd-logind: Suspending...
kernel: PM: suspend entry (deep)
kernel: PM: suspend exit
```

### What keeps the screen awake

Suspend only arrives once the panel has been off long enough for phosh to mark
the session idle, so anything that lights the panel resets the clock. phoc logs
both edges, which makes the pattern easy to read:

```sh
journalctl --since -70min | grep -E "Modesetting|Turning off"
```

Read those rather than `/sys/class/drm/card*/card*-DSI-1/dpms`, which sits at
`On` whatever phoc has done to the output and will have you chasing a blanking
bug that is not there.

A notification wakes the panel for almost exactly 15 seconds and lets it go
again. Those arrive on a regular cadence and are preceded in the journal by
feedbackd reaching for the notification LED, which it cannot open:

```
feedbackd: Failed to set led pattern: Failed to open
  /sys/devices/platform/leds/leds/blue:indicator/pattern: Permission denied
```

### Checking it

```sh
cat /sys/power/suspend_stats/success   # does the counter move at all
systemd-inhibit --list                 # nothing on `sleep` in `block` mode
loginctl show-session <id> -p IdleHint # phosh's hint, the input logind acts on
```

An SSH session keeps the manager hint low for as long as it is open, so the
counter cannot be watched over SSH — log to a file from a `systemd-run` unit,
disconnect, and read it afterwards.

To force one without waiting, `rtcwake` suspends and comes back on its own,
which is the safe way to test remotely since a resume failure otherwise needs
the power button:

```sh
sudo rtcwake -m mem -s 120
```

`rtcwake -m no -s 900` arms only the alarm, which is the way to make a test that
ends in a real idle suspend recover by itself. Run either under `systemd-run
--unit=… --no-block` so it survives the SSH session dropping, and give the script
an absolute shebang: `systemd-run` starts with a minimal `PATH` where `env bash`,
`cat` and `date` are all missing.

## Recovering a deeply discharged battery

The radios run off the battery rail, not off USB — `vmmc-supply = <&reg_vbat_wifi>`
— so a flat cell means no WiFi, no Bluetooth and no modem however well the
software is configured. Pine64 say the same: those parts "do not work without a
battery and with a drained battery, even when enough power is supplied via the
USB Type-C port".

A cell that has fallen far enough looks alarmingly like a dead one. At 0.13V the
gauge reported `capacity 0`, `current_now 0` and a voltage that drifted around in
a ~30mV band for over an hour across five different power sources. That is not
proof of a dead pack, and it is worth not concluding so — it recovered.

### The short version

1. Install postmarketOS, or anything else running a megi kernel.
2. Start the phone up with the charger already connected.
3. Leave it for a few hours.

That is the whole procedure now. Everything below this is why it works and what
was needed before the kernel was right — the elaborate JumpDrive dance in
[What actually helped](#what-actually-helped) was working around mainline
refusing to charge at all, which
[pinephone.nix](../nix/4-platforms/devices/pinephone/pinephone.nix) has since settled.

Do **not** improvise a charger. USB is 5V against a 4.2V maximum with no current
limit, and a cell that has sat at 0.13V is the highest-risk case there is. A
bench supply at ~4.0V with a 50–100mA limit is the legitimate version; a NiMH
charger such as the BQ-CC65 is the wrong chemistry entirely.

### How the AXP803 charger works

Sources: the [AXP803 datasheet](https://files.pine64.org/doc/datasheet/pine64/AXP803_Datasheet_V1.0.pdf)
(§9.4, and the register map) and the [PinePhone v1.2 schematic](https://files.pine64.org/doc/PinePhone/PinePhone%20v1.2%20Released%20Schematic.pdf)
(page 06, PMIC).

The PMIC sits on the sunxi RSB bus at 0x3a3, and every register below is readable
on a running system:

    sudo cat /sys/kernel/debug/regmap/sunxi-rsb-3a3/registers

Charging runs as a three-stage profile, all of it in hardware — the kernel
configures it and reads it back, but does not drive it:

| Stage | Entry | Current |
| --- | --- | --- |
| Trickle / pre-charge | VBAT < `VTRKL`, fixed at **3.0V** | `ITRKL`, fixed at **10% of ICHRG** = 120mA |
| Constant current | VBAT > 3.0V | `ICHRG`, REG 33H[3:0] — 1200mA |
| Constant voltage | VBAT near `VTRGT` | tapering |
| Done | VBAT > VTRGT-0.1V **and** I < 10% ICHRG | 0 |

Two safety timers cap it (REG 34H): pre-charge 50 minutes, fast charge 8 hours.
On expiry the charger drops into **safe mode**, which trickles a fixed **5mA**
until the pack reaches VTRGT-0.1V. Safe mode is reported in REG 01H[3]. The timer
holds while charge current is under 20% of ICHRG, so a slow charge does not itself
trip it.

Separately, and this is the part that bites: the pack's **NTC thermistor is wired
to the PMIC's TS pin** and gates charging entirely. The schematic confirms it is
a real sensor rather than a stand-in — J600 pin 3 (`TS`) reaches the AXP803
through R630, a 0R link, and the note on page 06 reads *"IF use the battery
temperature sensor: A=NC, otherwise: A=10k"* with R603 fitted **NC**. So there is
no 10k substitute resistor: what the PMIC measures is the cell's own thermistor.

    REG 38H  VLTF-charge   A5H   2.112V    under-temperature limit
    REG 39H  VHTF-charge   1FH   0.397V    over-temperature limit
    REG 58H/59H            TS pin ADC, 12-bit, 0.8mV per LSB
    REG 84H[1:0]           10 = protection active when charging and discharging

The NTC is a negative-tempco part, so **hot reads low**. Datasheet Table 9-27
gives 0.467V at 40°C, 0.394V at 45°C, 0.284V at 55°C. Anything below `VHTF`
counts as over temperature, and §9.4 is explicit about the consequence: *"charger
will stop charging and REG 01H[6] change to 0 to reflect the status."*

Those three rows also calibrate the pin, which makes it far more useful than a
temperature reading. Dividing voltage by resistance gives 79.97, 80.02 and
80.00µA — **the TS current source is 80µA**, so the ADC is an ohmmeter:

    R(ohms) = TS(volts) / 80e-6      or      R = LSB * 10

No multimeter required, which matters because the pack has to be in the phone to
be measured at all. For reference, the OTP limit of 0.397V is **5.0k**.

**The PinePhone's pack uses a 3k NTC, not the 10k the AXP803's defaults assume.**
That single fact is the whole bug, and it is documented only in megi's kernel,
where the PinePhone thermal block spells the curve out in ohms:

    Charging:
      0 - 15 °C:  9750 Ohm - 4710 Ohm
     15 - 50 °C:  4710 Ohm - 1080 Ohm
    Discharging:
    -10 °C : 16500 Ohm      55 °C : 896 Ohm

### What Thor's PMIC actually reports

    00: f7    VBUS present and valid; VBAT < 3.5V; direction = charging
    01: 30    bit6=0 NOT CHARGING; bit5/4 battery present and valid; bit3=0 not safe mode
    33: c5    charger enabled, 4.2V target, 1200mA  (the default, nothing misconfigured)
    34: 45    pre-charge timer 50 min, fast charge 8h  (also default)
    39: 1f    over-temperature limit 0.397V
    58: 0b  59: 03    TS = 0x0B3 = 179 LSB = 143mV

**143mV against a 397mV limit**, so the PMIC refuses to charge. 143mV is 1.8k,
and against the 3k curve above that interpolates to **about 38°C** — an entirely
normal temperature for a phone that has been running. The pack is fine. The
threshold is simply wrong for it, because 5.0k is where a 10k NTC would sit at
roughly 45°C and where a 3k NTC never sits at all outside of freezing.

That single fact explains the rest. REG 01H[6] reads 0 exactly as the datasheet
says it should, the charger is enabled and correctly configured but not charging,
and the "pulsing" seen on the console — voltage cycling through three repeating
values, current alternating 5/7/10mA — is the charger retrying and being cut off
again, against the 57.6mV hysteresis the datasheet specifies for the OTP
threshold.

The driver's `health` attribute says `Good`, which does **not** contradict this:
mainline `axp20x_battery` derives health from REG 01H[7], the PMIC *die*
temperature, and never looks at the pack's TS reading.

The thermistor is **live and accurate**, established by putting a bag of frozen
peas on the pack and watching the ADC: TS rose from 180 to 222 LSB, the right
direction for a negative-tempco part. In ohms that is 1.8k → 2.2k, which on the 3k
curve is 38°C → 33°C. A 5°C drop from surface cooling through the back cover, and
it agrees with the independent B-value estimate. Nothing about the pack is faulty.

An earlier reading of this evidence recorded here — that the NTC was the wrong
value or shunted by corrosion — was wrong, and came entirely from assuming a 10k
part. The measurements were right; the reference was not. It is worth not
replacing a healthy battery on the strength of it.

### Why mainline cannot charge this phone

Nothing sets the thresholds for the actual hardware. The AXP803 powers up with
VHTF at 1FH, tuned for a 10k NTC, and mainline's `axp20x_battery` never
reprograms it on the PinePhone — the driver's only temperature handling is in
`axp717_set_battery_info()`, for a different PMIC. So a healthy 3k NTC at any
ordinary room temperature reads as over-temperature and charging is refused.

megi's tree fixes it, guarded on `of_machine_is_compatible("pine64,pinephone-1.2")`:

    regmap_write(regmap, 0x38,  9750 * 80 / 12800);  // V_LTF-charge
    regmap_write(regmap, 0x39,  1080 * 80 / 12800);  // V_HTF-charge
    regmap_update_bits(regmap, 0x84, 0x37, 0x31);    // TS pin only when charging

The `* 80 / 12800` is the 80µA current source and the 12.8mV-per-LSB register
step, so those constants are resistances in ohms. `1080 * 80 / 12800` truncates to
6, which is 76.8mV, or **960 ohms** — comfortably under the 1.8k the pack reads,
so charging proceeds.

That is the fix. It needs no patch and no hardware change: the kernel in
[pinephone.nix](../nix/4-platforms/devices/pinephone/pinephone.nix) already carries it.

**Confirmed on hardware.** Booting postmarketOS from an SD card — same megi tree,
eMMC untouched — produced:

    [0.724851] axp20x-battery-power-supply: Configuring battery thermal regulation for Pinephone
    status Charging   current_now 1312000   voltage_now 3573900   health Good

1.3A, against 5-11mA and a voltage stuck at 2.9V all day under mainline. The cell
took the current immediately, which settles that it was never the problem.

Worth keeping as a recovery trick: REG 39H resets only on a genuine power-on
reset, and mainline never writes it, so **booting any megi-based system once
leaves the threshold corrected for mainline too**. A 30-second postmarketOS boot
from SD unblocks charging on the installed NixOS until the pack is disconnected or
run flat.

Two things follow. Do **not** add `x-powers,no-thermistor` handling to the AXP803
path to force charging — it would disable a protection megi has configured
correctly for this exact battery, on a phone whose pack has been deeply
discharged, which is when thermal limits matter most. And a 10k resistor across
the TS contacts would be wrong for the same reason.

Overriding the threshold needs a kernel change, because
`/sys/kernel/debug/regmap/sunxi-rsb-3a3/registers` is mode `-r--------`. That is
**not** a Kconfig option that happens to be off — `regmap-debugfs.c` reads

    #undef REGMAP_ALLOW_WRITE_DEBUGFS
    #ifdef REGMAP_ALLOW_WRITE_DEBUGFS

with a comment that there is deliberately *"no real compile time configuration
option for this feature, people who want to use this will need to modify the
source code directly"*, and singling out PMICs as the reason. The `#undef` sits
above the guard, so `-D` on the command line is discarded before it is read. The
same symbol picks 0600 over 0400 for the `registers` file further down.

[pinephone.nix](../nix/4-platforms/devices/pinephone/pinephone.nix) flips it to `#define` with
a `substituteInPlace --replace-fail`, so the build breaks loudly if that line ever
moves. Once the megi kernel is running, REG 39H and REG 84H become writable and
the thermistor threshold is testable without a rebuild per attempt.

### What the readings mean

    status       Charging      claims charging
    current_now  0             but nothing is flowing
    voltage_now  126000        0.13V, against a 2.9V minimum

`voltage_min` is 2.9V and `voltage_max` 4.2V, so anything under 2.9V is below the
charger's threshold. Below that the AXP803 sits in **pre-charge**, trickling a
few milliamps deliberately: pushing real current into a deeply discharged lithium
cell is how fires start. `constant_charge_current` is 1.2A, but none of that is
used until the cell crosses roughly 3.0V.

The gauge reads `capacity 0` and `energy-full 0 Wh` throughout, because it cannot
characterise a pack it has never seen at a plausible voltage. Ignore both until
the voltage is sensible.

### What actually helped

Recovery came from cutting the phone's own draw until the trickle got ahead:

1. **Boot JumpDrive from an SD card** rather than the installed system. It is a
   minimal initramfs, so the phone draws very little, and it never reaches a
   heavy phase to brown out on. Note its kernel has no `axp20x_battery`, no
   `/lib/modules` and no `modprobe`, so the gauge cannot be read from there —
   charge first, measure afterwards.
2. **Remove the SD card, detach the keyboard dock, and switch off the DIP
   switches** for the radios. Fewer subsystems powered means more of the input
   reaches the cell.
3. **Use a lower-wattage supply if it is stuck in a boot loop.** The phone powers
   on whenever external power appears; from a flat cell it browns out within a
   second and retries, and each attempt burns more than the trickle delivers. A
   weaker source can fail to trigger the power-on at all, letting charge
   accumulate.

Watch progress on the serial console: each boot attempt reaching a later stage —
SPL, then U-Boot, then the menu, then the kernel — is the charge climbing.

### What did not help

Stopping the graphical session and blanking the display moved charge current from
7mA to 5mA, which is to say nothing at all. Pre-charge is a state machine keyed
on cell voltage, not a power budget, so reducing load once the system is idle
changes nothing. Only crossing ~3.0V does.

### Monitoring

    cat > /tmp/batt <<'EOF'
    B=/sys/class/power_supply/axp20x-battery
    V=$(cat $B/voltage_now); I=$(cat $B/current_now)
    echo "state    $(cat $B/status)   capacity $(cat $B/capacity)%"
    awk -v v=$V -v i=$I 'BEGIN{printf "voltage  %.3f V\ncurrent  %.0f mA\n", v/1000000, i/1000}'
    date "+checked   %H:%M:%S"
    EOF
    watch -n5 sh /tmp/batt

Take the trend from several readings minutes apart. A single sample is unreliable
— the SoC draws from the same rail, so the voltage sags and recovers, and one
high reading is not progress.

### Supply limits

    usb_type  Unknown [SDP] DCP CDP

The bracketed entry is what was detected. **SDP** is an ordinary USB port and caps
at 500mA — that is what a laptop gives. **DCP** is a wall charger, 1.5A or more.
`input_current_limit` reads 3A but that is only the PMIC's ceiling, not what it
will draw.

This does not matter during pre-charge, where only milliamps flow. It matters
immediately afterwards, when the target becomes 1.2A and a 500mA port halves the
rate. USB-PD would lift this, but PD needs the ANX7688 driver that mainline does
not have — which is why detection falls back to BC1.2 heuristics in the first
place.

### Turning the display off

Useful for leaving the phone somewhere, though as noted it does not speed up
charging:

    sudo systemctl isolate multi-user.target
    echo 0 | sudo tee /sys/class/backlight/backlight/brightness
    echo 4 | sudo tee /sys/class/backlight/backlight/bl_power
    echo 0 | sudo tee /sys/class/vtconsole/vtcon1/bind

The brightness write silently fails while phosh is running — it resets it — so
stop the session first and check `actual_brightness` afterwards rather than
assuming. The last line unbinds the framebuffer console, which is what leaves a
blinking cursor on the panel even after blanking. `systemctl isolate
graphical.target` puts it all back.

## Unlocking

Thor's root is btrfs inside LUKS (`technet.filesystems.root.backend = "btrfs-luks"`).
Slot 1 is the clevis binding and slot 0 the passphrase. Clevis unlocks it
against Odin's tang server, which means it only unlocks where tang is reachable
**and** Odin's session is unlocked — see [odin.md](odin.md). Away from home it
falls back to prompting.

The prompt is systemd's console agent with buffyboard drawing a touch keyboard
under it ([`buffyboard.nix`](../nix/5-modules/mobile/buffyboard.nix)). It
replaced unl0kr because buffybox 3.x removed unl0kr's software rotation, while
buffyboard follows the console's rotation, so the prompt turns with the panel
when the firmware has marked it sideways for the keyboard case. The case types
straight into the console.

Initrd networking comes from the USB gadget in
[`10-initrd-usb-gadget.nix`](../nix/5-phone/1-system/10-initrd-usb-gadget.nix),
which brings up a CDC ECM link on `172.16.42.1` and reaches tang at
`172.16.42.2`. The matching side on Odin is
[`19-thor-usb-link.nix`](../nix/3-laptop/1-system/19-thor-usb-link.nix).

The passphrase is stored as `thor_encryption_key` in `secrets/admin/nixtool.yaml`.

Serial cannot answer the prompt: Plymouth ignores serial consoles and the line
looks frozen through a successful unlock. Answer it over initrd SSH instead, with
`-tt` and exactly one trailing newline; one run answers every prompt:

```sh
printf '%s\n' "$(sudo cat /run/secrets/thor_encryption_key)" \
  | ssh -tt -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      root@thor.lan '/usr/bin/systemd-tty-ask-password-agent --query'
```

systemd creates nested subvolumes under `@root` (`tmp`, `var/tmp`, `srv`,
`var/lib/portables`, `var/lib/machines`), so a rollback has to delete them before
their parent.

## Location

- A QMI LOC session sends NMEA only over QMI; `/dev/ttyUSB1` stays silent.
  [`gnss.nix`](../nix/4-platforms/devices/pinephone/gnss.nix) bridges it to a socket, and
  works around qmicli writing into a closed socket forever, which keeps GNSS
  powered. Check a fix outdoors with `sudo nc -U /run/gnss-nmea.sock`, reading GGA
  and GSV; indoors the receiver sees no satellites.
- geoclue never answers `GetClient` from a uid with no agent, and on Thor only
  phosh registers one, for `beatlink`. Run geoclue clients as `beatlink` user
  units; `isSystem = true` does not bypass this.
- Thor's Mali-400 offers only GLES 2.0. Organic Maps and MapLibre need 3.0 and
  fall back to unusably slow software rendering; a map app here has to draw with
  GLES 2.0 or a raster path such as SDL2. Prove GPU use by finding
  `/dev/dri/renderD128` in `/proc/<pid>/fd`.

## Rotation

The same docked pose has three numbers. U-Boot's `rot` names the content's
rotation, the device-tree `rotation = <90>` on the panel names its physical pose
(DRM "Right Side Up", which Plymouth, fbcon and wlroots follow), and wlroots maps
that to wl transform 270. U-Boot's fixups reach the device tree systemd-boot
loads through the EFI DT fixup protocol. To change the docked pose, change U-Boot's
`rot`, the DT `rotation` and the `landscape` value in
[`dock-rotation.nix`](../nix/4-platforms/devices/pinephone/dock-rotation.nix) together, and
check the result on the phone.
