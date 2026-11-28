# FluidNC for the Sculpfun 32-bit (ESP32) laser board

A ready-to-use [FluidNC](https://github.com/bdring/FluidNC) configuration for Sculpfun's
32-bit ESP32 motherboard, plus everything needed to back up the stock firmware, switch to
FluidNC, and go back again.

The firmware an S9 comes with has no wireless at all. Sculpfun's S30 firmware also runs on
this board and adds **Bluetooth**, but its WiFi is compiled out, even though the ESP32 has
it. Getting **WiFi** is the main reason to switch. FluidNC runs on the same ESP32 and gives you:

- **WiFi, two ways:**
  - **Access point:** the laser creates its own network. Join it from a laptop or phone,
    with no router and no cable.
  - **Station:** the laser joins your existing WiFi, like any other device on your network.
  - By default it tries your network first and falls back to its own access point.
- **LightBurn over the network:** a GRBL device on TCP port 23, from any computer.
- a built-in **web UI** (jog, console, files) and WebDAV file access, also over WiFi
- the **same motion settings** as the stock firmware (steps/mm, speeds, accelerations,
  travel, homing, laser PWM)
- **air assist** on `M8` / `M9`, as LightBurn expects

USB keeps working as before, as a fallback.

Every pin in [`config.yaml`](config.yaml) was taken from the Sculpfun firmware running on
the board (disassembly plus its boot log) and then tested on real hardware. Sculpfun's published
source turned out to be **wrong for this board** in two places, see
[Differences from Sculpfun's published source](#differences-from-sculpfuns-published-source).

> [!WARNING]
> This controls a laser. Wear laser safety glasses, keep the beam blocked or the laser
> powered off while testing, and never leave a running laser unattended. Flashing third-party
> firmware is at your own risk. Always make the backup described below first.

## Contents

- [Is this your board?](#is-this-your-board)
- [Pin map](#pin-map)
- [Differences from Sculpfun's published source](#differences-from-sculpfuns-published-source)
- [Stock settings carried over](#stock-settings-carried-over)
- [Installation](#installation)
  - [1. Back up the stock firmware](#1-back-up-the-stock-firmware)
  - [2. Flash FluidNC](#2-flash-fluidnc)
  - [3. Load the config](#3-load-the-config)
  - [4. Connect it to your WiFi](#4-connect-it-to-your-wifi)
  - [5. First-run checks](#5-first-run-checks)
- [WiFi setup: access point and station](#wifi-setup-access-point-and-station)
- [LightBurn setup](#lightburn-setup)
- [Air assist](#air-assist)
- [Going back to the stock firmware](#going-back-to-the-stock-firmware)
- [Building FluidNC from source](#building-fluidnc-from-source)
- [How the pins were found](#how-the-pins-were-found)
- [Repository layout](#repository-layout)
- [Credits and license](#credits-and-license)

## Is this your board?

This config was built and tested on a **Sculpfun S9 fitted with Sculpfun's 32-bit
motherboard**. Check that yours matches before flashing anything.

<p align="center">
  <img src="docs/board.png" alt="Sculpfun 32-bit motherboard: ESP32-WROOM-32UE module next to the USB-B socket, two stepper drivers with heatsinks, laser and limit connectors" width="480">
  <br>
  <sub>The Sculpfun 32-bit motherboard. Photo: Sculpfun, from the
  <a href="https://es.sculpfun.com/products/sculpfun-placa-base-32-bits">Sculpfun store</a>.</sub>
</p>

**Hardware**

- "SCULPFUN" logo, silkscreen `De By LYz` and revision date `20220817`
- Espressif **ESP32-WROOM-32UE** module, the variant with a small U.FL antenna socket
  (WiFi needs an antenna plugged in there for decent range)
- USB-B socket with a **CH340** USB-serial chip (USB ID `1a86:7523`)
- two stepper drivers under heatsinks (X and Y), a laser connector marked `V+ V- PWM`,
  limit switch connectors marked `Y G V`, a DC barrel jack and a rocker switch
- ESP32-D0WD chip, 8 MB flash

**Firmware**

In this README, **stock firmware** means Sculpfun's **S30 firmware, build `1.1h.20230903`**.
That is what was running on the test board, and every pin and setting here was taken from
it. It is not what an S9 comes with: the S9's original firmware has no Bluetooth, and S9
owners can flash the S30 firmware to get it. The pins belong to the board, not to the firmware,
so the config applies whichever of the two you have. The settings table further down,
though, comes from the S30 build.

To check which one you have, open a serial terminal at 115200 baud (or LightBurn's console)
and send:

| Command | Expected reply on the S30 firmware |
|---|---|
| `$I` | `[VER:1.1h.20230903:]` and `[OPT:V,15,128]` |
| `[ESP800]` | `FW version:1.1h (20230903) # FW target:grbl-embedded # FW HW:Direct SD ...` |
| `$S` | includes `$Radio/Mode=BT` and `$Bluetooth/Name=Sculpfun S30` |
| `[ESP400]` | `Radio/Mode` options are only `BT` and `NONE` (no WiFi) |

Despite the `1.1h` in the version string, this is Grbl_ESP32, not 8-bit GRBL. The
Bluetooth name is `Sculpfun S30` even on an S9, because it is the S30 firmware.

If you still have the original S9 firmware, the replies will differ and the hardware checks
above are what matter. Back it up before flashing all the same: the flash dump in step 1
works whatever firmware is on the board.

If your board differs (another revision date, different connectors), **do not assume the
same pins**. The [How the pins were found](#how-the-pins-were-found)
section shows how to check.

## Pin map

| Function | GPIO | In `config.yaml` | How it was verified |
|---|---|---|---|
| X step | 27 | `gpio.27:low` | constant argument to the stock stepper setup; stock `$Stepper/StepInvert=XZ`; motion tested |
| X direction | 26 | `gpio.26:low` | same call; stock `$Stepper/DirInvert=XZ`; motion tested |
| Y step | 33 | `gpio.33` | same call; motion tested |
| Y direction | 32 | `gpio.32` | same call; motion tested |
| Stepper enable (shared, X and Y) | 25 | `gpio.25` | stock `pinMode(25, OUTPUT)`; high disables the drivers |
| X limit switch | 34 | `gpio.34` | stock limit pin table; stock boot log; tested |
| Y limit switch | 35 | `gpio.35` | stock limit pin table; stock boot log; tested |
| Laser PWM | 4 | `gpio.4`, 2 kHz | stock boot log `Laser spindle on Pin:GPIO(4) ... Freq:2000Hz`; stock PWM teardown uses GPIO 4 |
| Air assist, flood (`M8`) | 21 | `gpio.21` | stock `coolant_get_state()`; pump confirmed by a GPIO sweep |
| Air assist, mist (`M7`) | 22 | `gpio.22` | stock `coolant_get_state()`; held low so the pump driver never floats |
| Z step / direction | 14 / 12 | not used | defined in the stock firmware, but the board has no Z driver |

Notes:

- **Limit switches are active-high.** With `:low` FluidNC reports `Pn:XY` at rest and refuses
  to start (`ALARM:1`). GPIO 34 and 35 are input-only pins without internal pull-ups, so do
  not add `:pu`.
- **X step and direction are inverted** (`:low`) exactly like the stock firmware
  (`$2=5`, `$3=5`). Y is not.
- The ESP32 has no laser enable pin on this board (`enable_pin: NO_PIN`).
- FluidNC always creates a Z axis. The config gives it the stock Z values with a
  `null_motor`, so `$$` looks like stock and nothing physical moves.

## Differences from Sculpfun's published source

Sculpfun publishes the source for its S30 firmware at
[Sculpfun-design/S30-Series-Software-Firmware](https://github.com/Sculpfun-design/S30-Series-Software-Firmware)
(machine file `Grbl_Esp32/src/Machines/SculpFun.h`). The S30 firmware analysed here is a
**later build** (20230903, while the repository's last commit is from June 2023), and it
differs from that source:

| | Published source | S30 build 20230903 (on this board) |
|---|---|---|
| Air assist pins | flood 16, mist 17 | **flood 22, mist 21** |
| Z axis | commented out | **Z stepper on GPIO 14 / 12** |
| WiFi, telnet, web UI | enabled in `Config.h` | **compiled out**, Bluetooth only |
| Machine name | `SculpFun S30` | `Sculpfun S30` |

X/Y step, direction, enable, limit and laser pins match the source. **Do not use 16/17 for
air assist on this board**: `M8` on GPIO 16 does nothing.

## Stock settings carried over

The full stock output of `$$`, `$S`, `$#`, `$N`, `$G`, `$I`, `[ESP800]` and `[ESP400]` is in
[`stock-settings/`](stock-settings/). Everything with a FluidNC equivalent is in
`config.yaml`:

| Stock setting | Stock value | FluidNC equivalent |
|---|---|---|
| `$0` step pulse | 10 µs | `stepping.pulse_us: 10` |
| `$1` stepper idle delay | 25 ms | `stepping.idle_ms: 25` |
| `$2` / `$3` step / direction invert | 5 (X and Z) | X `step_pin` and `direction_pin` with `:low` |
| `$4` enable invert | 0 | `shared_stepper_disable_pin: gpio.25` (no `:low`) |
| `$5` limit invert | 0 | limit pins active-high (no `:low`) |
| `$11` junction deviation | 0.010 | `junction_deviation_mm: 0.010` |
| `$12` arc tolerance | 0.002 | `arc_tolerance_mm: 0.002` |
| `$20` / `$21` soft / hard limits | off / off | `soft_limits: false`, `hard_limits: false` |
| `$22` homing, `$Homing/Cycle0=XY` | on, X and Y together | `homing.cycle: 1` on X and Y |
| `$23` homing direction invert | 7 (towards minimum) | `positive_direction: false` |
| `$24` / `$25` homing feed / seek | 200 / 3000 mm/min | `feed_mm_per_min: 200`, `seek_mm_per_min: 3000` |
| `$26` homing debounce | 250 ms | `settle_ms: 250` |
| `$27` homing pull-off | 2 mm | `pulloff_mm: 2` |
| `$X/Home/Mpos`, `$Y/Home/Mpos` | -2 | `mpos_mm: 0` (stock sets `mpos + pulloff` = 0 after homing) |
| `$30` / `$31` max / min S | 1000 / 0 | `speed_map: 0=0.000% 1000=100.000%` |
| `$32` laser mode | on | `Laser:` section |
| `$Spindle/PWM/Frequency` | 2000 Hz | `pwm_hz: 2000` |
| `$100` / `$101` steps/mm | 80 / 80 | `steps_per_mm: 80` |
| `$110` / `$111` max rate | 6000 mm/min | `max_rate_mm_per_min: 6000` |
| `$120` / `$121` acceleration | 1000 mm/s² | `acceleration_mm_per_sec2: 1000` |
| `$130` / `$131` max travel | 410 / 400 mm | `max_travel_mm: 410` / `400` |
| `$102` / `$112` / `$122` / `$132` (Z) | 250 / 1000 / 1000 / 200 | `z:` axis with `null_motor` |
| `$Coolant/Delay/TurnOn` | 1 s | `coolant.delay_ms: 1000` |
| `$Message/Level` | None | not in the config; send `$Message/Level=None` once if you want stock behaviour |

Not carried over: Bluetooth (replaced by WiFi), the Trinamic settings
(`Current`, `Microsteps`, `StallGuard`; they have no effect with this board's drivers),
and `$40` / `$41` (both 0 on stock).

Comparing `$$` on both firmwares, all 20 shared numeric settings match except `$23`, which
differs only in the Z bit (Z is never homed).

## Installation

You need a USB cable, Python 3 and [esptool](https://docs.espressif.com/projects/esptool/en/latest/esp32/)
(`pip install esptool`). Close LightBurn and anything else using the serial port first.

> [!NOTE]
> Some Linux distributions package esptool without its "stub flasher" (Debian and Ubuntu
> do this for licensing reasons). Reading flash then fails or is extremely slow. Install
> esptool from PyPI instead, for example in a virtual environment.

The examples use `/dev/ttyUSB0`. On macOS the port looks like `/dev/cu.usbserial-XXXX`,
on Windows `COM3`. They use esptool 5 command names (`read-flash`, `write-flash`). With an
older `esptool.py`, use the underscore forms (`read_flash`, `write_flash`).

### 1. Back up the stock firmware

Do this first. It is your only way back.

1. **Save the settings as text.** In a serial terminal or LightBurn's console, run `$I`,
   `[ESP800]`, `$$`, `$S`, `$#` and `$N` and save the output. Or use the script in this repo:

   ```sh
   pip install pyserial
   python3 tools/grbl-capture-settings.py /dev/ttyUSB0 my-stock-settings
   ```

2. **Dump the whole 8 MB flash.** esptool resets the board into its bootloader by itself,
   no button needed.

   ```sh
   esptool --chip esp32 -p /dev/ttyUSB0 flash-id
   esptool --chip esp32 -p /dev/ttyUSB0 -b 230400 read-flash 0 ALL sculpfun-stock-full.bin
   esptool --chip esp32 -p /dev/ttyUSB0 -b 230400 verify-flash 0 sculpfun-stock-full.bin
   ```

   `flash-id` should report `Detected flash size: 8MB`. The `verify-flash` step must end
   with `Verification successful (digest matched)`. Flash encryption and secure boot are off
   on this board, so the dump can be written back as it is.

   If the read fails with `Corrupt data, expected 0x1000 bytes but received ...`, the serial
   link is dropping bytes (common through USB hubs, long cables or virtual machines). Use a
   lower baud rate, or the chunked dumper, which reads 512 KB pieces and retries bad ones:

   ```sh
   tools/esp32-dump-chunked.sh /dev/ttyUSB0 sculpfun-stock-full.bin 230400
   ```

Keep the `.bin` and the settings somewhere safe.

### 2. Flash FluidNC

Tested with **FluidNC v4.1.1**, WiFi build. Download `fluidnc-v4.1.1-posix.zip` (Linux and
macOS) or `fluidnc-v4.1.1-win64.zip` from the
[FluidNC releases](https://github.com/bdring/FluidNC/releases), unpack it, and run from
that folder:

```sh
sh erase.sh          # optional: wipes everything, including the old Grbl_ESP32 settings
sh install-wifi.sh   # bootloader, partition table and firmware
sh install-fs.sh     # local filesystem with the web UI
```

FluidNC's partition table has the same layout as the stock firmware (settings at `0x9000`,
firmware slots at `0x10000` and `0x1f0000`, filesystem at `0x3d0000`).

If you prefer plain esptool, these are the offsets:

| Image | Offset |
|---|---|
| `bootloader.bin` | `0x1000` |
| `partitions.bin` | `0x8000` |
| `boot_app0.bin` | `0xe000` |
| `firmware.bin` | `0x10000` |
| `littlefs.bin` | `0x3d0000` |

After a reset FluidNC starts its own access point: SSID `FluidNC`, address `192.168.0.1`.

### 3. Load the config

FluidNC reads `config.yaml` from its local filesystem. Pick one way to put it there:

- **Web UI:** join the `FluidNC` WiFi, open <http://192.168.0.1>, upload `config.yaml` in the
  file manager, then restart.
- **WebDAV over the network** (FluidNC v4 mounts its filesystem at `/flash`):

  ```sh
  curl -T config.yaml http://<laser-ip>/flash/config.yaml
  curl http://<laser-ip>/flash/config.yaml | cmp - config.yaml && echo uploaded
  ```

Then restart FluidNC by sending `$Bye`, or by power-cycling. Check the startup log with `$SS`
(it is only filled while `$Message/Level` is `Info`, the FluidNC default). You should see
`Machine Sculpfun S9 (32-bit board)`, the X and Y motors and limits, the laser on `gpio.4`
and no errors.

### 4. Connect it to your WiFi

Right after flashing, the laser is already on WiFi as an access point (`FluidNC`, password
`12345678`). To have it join your own network instead, send this over USB, telnet or the
web UI console:

```
$Sta/SSID=YourNetworkName
$Sta/Password=YourPassword
$Bye
```

That is the minimum. The next section covers both modes in full, including how to do it
from a phone and how to secure the access point.

### 5. First-run checks

Do these in order, with the laser module covered or switched off where possible.

1. **Status.** `?` should say `<Idle|...>` with no `Pn:` field. `Pn:XY` at rest means the
   limit polarity is wrong.
2. **Limit switches.** Press each switch by hand and send `?`. You should see `Pn:X`, then `Pn:Y`.
3. **Motion.** Jog a few millimetres, for example `$J=G91 X10 F1000` and `$J=G91 Y10 F1000`.
   Check the direction and that 10 mm really is 10 mm.
4. **Homing.** `$H` should move to the front-left corner, back off 2 mm and end at `0,0`.
5. **Laser.** With safety glasses on and scrap material under the head, burn a short line at
   low power: `M3 S20`, then `G91 G1 X5 F600`, then `M5`. In laser mode the laser only fires
   while moving, so `M3` on its own does nothing visible.
6. **Air assist.** `M8` should start the pump, `M9` should stop it.

## WiFi setup: access point and station

FluidNC has four WiFi modes, set with `$WiFi/Mode`:

| Mode | What the laser does | Use it when |
|---|---|---|
| `STA>AP` (default) | joins your network; if that fails, starts its own access point | you normally use your home or shop WiFi |
| `STA` | only joins your network; no WiFi at all if that fails | you want no access point broadcasting, ever |
| `AP` | only runs its own access point | there is no WiFi where the laser is, or you want it isolated |
| `Off` | no WiFi | USB only |

WiFi settings are stored on the ESP32 itself, not in `config.yaml`. Uploading a new config
does not touch them. `erase.sh` wipes them.

Requirements for both modes:

- **2.4 GHz only.** The ESP32 cannot see 5 GHz networks.
- **An antenna.** The ESP32-WROOM-32**UE** module on this board has no antenna on the board,
  only a U.FL socket. Without an antenna plugged in, range is a few centimetres.
- Send the commands below over USB (115200 baud, any serial terminal or LightBurn's console),
  over telnet (port 23), or in the web UI's console. Changes apply after a restart (`$Bye`).

### Access point mode

Out of the box FluidNC starts an access point with these defaults:

| Setting | Default | Command to change it |
|---|---|---|
| Network name | `FluidNC` | `$AP/SSID=MyLaser` |
| Password | `12345678` | `$AP/Password=something-long` (8 to 64 characters) |
| Laser's address | `192.168.0.1` | `$AP/IP=192.168.0.1` |
| Channel | 1 | `$AP/Channel=6` (1 to 14) |

To run the laser as an access point only:

```
$WiFi/Mode=AP
$AP/SSID=MyLaser
$AP/Password=choose-a-long-password
$Bye
```

Then join `MyLaser` from your computer or phone and use the laser at `192.168.0.1`:
the web UI at <http://192.168.0.1>, LightBurn at `192.168.0.1` port `23`.

> [!IMPORTANT]
> **Change the access point password.** `12345678` is FluidNC's public default, and anyone
> who joins the network can move the machine and fire the laser. This also applies to the
> fallback access point in `STA>AP` mode.

While your computer is joined to the laser's network, it usually has no internet on that
WiFi connection. A wired connection for the internet, or station mode, avoids that.

### Station mode (join your network)

**From a computer over USB or telnet:**

```
$Sta/SSID=YourNetworkName
$Sta/Password=YourPassword
$WiFi/Mode=STA>AP
$Hostname=sculpfun
$Bye
```

**From a phone, no cable needed:**

1. Join the laser's access point (`FluidNC`, password `12345678` on a fresh install).
2. Open <http://192.168.0.1>.
3. In the web UI's console, send the same `$Sta/SSID=...`, `$Sta/Password=...` and `$Bye`
   commands.
4. The laser restarts and joins your network. Your phone drops back to its usual WiFi.

If the laser cannot join (wrong password, out of range, 5 GHz only), `STA>AP` mode brings the
`FluidNC` access point back after a short wait, so you can try again from the phone.

**Network compatibility:** WPA2, or a WPA2/WPA3 mixed network, works. WPA3-only networks
often do not, especially with fast roaming (802.11r) enabled. A separate 2.4 GHz WPA2 network
for devices like this is the most reliable option.

**Finding the laser's address:**

- `$I` shows the mode, network, status and IP, for example
  `[MSG:Mode=STA:SSID=YourNetworkName:Status=Connected:IP=192.168.1.50:...]`
- with `$Hostname=sculpfun` set, `sculpfun.local` works on systems with mDNS
  (macOS, most Linux, Windows 10 and later)
- your router's list of connected devices

**Fixed IP address.** A DHCP reservation on your router is the easiest way. Or set it on
the laser:

```
$Sta/IPMode=Static
$Sta/IP=192.168.1.50
$Sta/Gateway=192.168.1.1
$Sta/Netmask=255.255.255.0
$Bye
```

### Security

The standard FluidNC WiFi build has **no login** on telnet (port 23), the web UI (port 80)
or WebDAV. Anyone who can reach the laser on the network can control it. Keep it on a
network you trust (a separate IoT network or VLAN is a good idea), change the access point
password, and use `$WiFi/Mode=STA` if you do not want the fallback access point.

## LightBurn setup

1. **Devices** → **Create Manually** → **GRBL**.
2. Connection: **Ethernet/TCP**, address `<laser-ip>` (or `sculpfun.local` if your system
   resolves mDNS), port **23**. USB still works as a **Serial/USB** device at 115200 baud.
3. Work area **410 x 400 mm**, origin **front left**.
4. In **Device Settings**, set **S-value max** to **1000**.
5. Enable **Air Assist** per layer as usual. LightBurn sends `M8` / `M9`.

If LightBurn's auto-home on startup is enabled, it re-homes every time FluidNC restarts.

## Air assist

The air-assist header is driven by a pair of pins, **GPIO 21 and 22**, used like an
H-bridge. Sculpfun's published air-pump code switches the pair in alternation (one high and
the other low, then the reverse, every 10 ms). The pump on the tested machine runs on a
steady signal, so plain FluidNC coolant control works: `M8` drives GPIO 21 high while
GPIO 22 stays low. `M7` drives GPIO 22. Avoid turning `M7` and `M8` on together, which puts
both sides high.

`coolant.delay_ms: 1000` copies the stock one-second pause after the air turns on.

If your pump does not run on `M8`, check it with a short test before changing anything: add
`user_outputs: digital0_pin: gpio.21` (with the coolant pins set to `NO_PIN`), restart, and
use `M64 P0` / `M65 P0` to switch it.

## Going back to the stock firmware

Write your backup back over everything:

```sh
esptool --chip esp32 -p /dev/ttyUSB0 -b 230400 write-flash 0 sculpfun-stock-full.bin
```

The dump includes the settings partition, so the board comes back exactly as it was, with
whichever Sculpfun firmware you had and all its `$` settings.

## Building FluidNC from source

The official release binaries work. If you want to build v4.1.1 yourself:

```sh
git clone --depth 1 --branch v4.1.1 https://github.com/bdring/FluidNC.git
cd FluidNC
python3 -m venv .venv && . .venv/bin/activate && pip install platformio
```

Two things to know:

- **Pin the ESP32 platform.** The `[common_esp32]` section points at the unpinned git
  version of `platform-espressif32`, which now brings GCC 15. The build then fails in
  `FluidNC/stdfs` with errors about `std::filesystem` internals. The official v4.1.1 binary
  was built with GCC 8.4.0 (`esp-2021r2-patch5`) and ESP-IDF 4.4.7. Pinning the platform
  gives you that toolchain again:

  ```ini
  [common_esp32]
  platform = platformio/espressif32@6.13.0
  ```

- **Run the build inside the virtual environment.** The build calls `python`, and many
  systems only have `python3` on the path (`'python git-version.py' exited 127`).

Then put this repo's `config.yaml` into `FluidNC/data/` and build the firmware and the
filesystem image:

```sh
cp /path/to/this/repo/config.yaml FluidNC/data/config.yaml
pio run -e wifi
pio run -e wifi -t buildfs
```

The images end up in `.pio/build/wifi/`. `boot_app0.bin` comes from
`~/.platformio/packages/framework-arduinoespressif32/tools/partitions/`.

## How the pins were found

Nothing here comes only from Sculpfun's source. Every pin was found in the Sculpfun firmware
that was actually running on the board (the S30 build), then confirmed on the hardware:

1. **Full flash dump** with esptool, then the partition table: standard Arduino layout,
   with the active firmware in `app0`.
2. **Disassembly** of `app0` (Xtensa, with radare2), after splitting the ESP32 image into
   its load segments:
   - the stepper setup function is called three times with constant arguments
     `(axis, step, dir, disable)`: `(X, 27, 26, none)`, `(Y, 33, 32, none)`, `(Z, 14, 12, none)`
   - `pinMode(25, OUTPUT)` for the shared stepper enable
   - the limit pin table in RAM reads `22 ff 23 ff ff ...`, which means X = 34, Y = 35 and
     nothing else
   - the laser PWM teardown detaches and resets the constant GPIO 4
   - `coolant_get_state()` reads GPIO 22 into the flood bit and GPIO 21 into the mist bit
3. **Stock boot log.** With `$Message/Level=Info` and a reset, the stock firmware prints the
   laser pin (`GPIO(4)`, 2000 Hz) and both limit pins (`GPIO(34)`, `GPIO(35)`). Restore
   `$Message/Level=None` afterwards.
4. **On FluidNC:**
   - `?` at rest gave the limit switch polarity
   - jogging and homing confirmed motor direction and homing
   - a GPIO sweep found the air pump: each candidate pin pulsed a different number of times,
     and counting the pump's pulses identified GPIO 21
   - `$GPIO/Dump` shows the live level of every pin, for example GPIO 21 going high on `M8`

## Repository layout

```
config.yaml                     FluidNC config for this board
stock-settings/                 stock firmware output: $I, [ESP800], $$, $S, [ESP400], $#, $N, $G
tools/esp32-dump-chunked.sh     flash dump in verified 512 KB chunks, with retries
tools/grbl-capture-settings.py  saves the stock settings to text files over USB
docs/board.png                  photo of the board (Sculpfun product image)
```

The stock firmware image itself is not included. Back up your own board.

## Credits and license

- [FluidNC](https://github.com/bdring/FluidNC) by bdring and contributors (GPL-3.0)
- Sculpfun's [S30 firmware source](https://github.com/Sculpfun-design/S30-Series-Software-Firmware) (Grbl_ESP32, GPL-3.0)
- Not affiliated with Sculpfun, FluidNC or LightBurn

The config, documentation and scripts in this repository are released under the
[MIT License](LICENSE). Use them at your own risk.
