<!-- SPDX-License-Identifier: MIT -->
# MacPi

*One board for the Macintosh Plus and 512Ke.*

MacPi clips over the Mac's 68000 and carries a **Raspberry Pi Zero 2 W** running
[Aurora68](https://github.com/farsonic/Aurora68). The Pi takes over the Mac's bus and runs its software. The 68000 stays in place.

Built for a 512Ke, the board also carries a **SCSI controller** (Z53C80) with active termination and a 26-pin header.
Built for a Plus, those parts are left off and the Plus's own SCSI chip is used.

> ## ⚠️ Untested prototype
> **This board has never been assembled, and its firmware has never run on real hardware.** Everything here has been checked
> only with KiCad, Quartus and simulation. There may be mistakes that damage the board, the Pi or the Macintosh. Don't build
> it unless you accept that risk and can debug it yourself.

![Top of the board](docs/board-top.png)

![Bottom of the board](docs/board-bottom.png)

## What it is meant to do

- **Run the Mac as a 68040-class machine,** with up to 128 MB of memory
- **Give a 512Ke a SCSI port,** which it never had
- **Add a colour second screen and sound** over HDMI
- **Start from disk images** on the SD card
- **Add WiFi, Bluetooth, and USB keyboards and mice**
- **Keep using the Mac's own** screen, keyboard, mouse and floppy, with its 68000 left in place

Apart from the SCSI port, all of this is Aurora68's work. None of it has been tried on this board yet.

**Fits:** the Macintosh Plus and 512Ke.
**Also needed:** a Raspberry Pi Zero 2 W, a microSD card, and your own Macintosh IIci ROM and System software. Nothing of Apple's is included.

## Two builds, one board

| | 512Ke build | Plus build |
|---|---|---|
| Parts fitted | All 72 | 36: everything except the SCSI parts (U9, U10, D2, J5, C19 to C23, R11 to R37) |
| SCSI | On the board (U9), to the header J5 | The Plus's own 5380 |
| CPLD firmware | [`cpld/512/`](cpld/512), ID `001055nn` | [`cpld/plus/`](cpld/plus), ID `00105Fnn` |
| In Aurora68's `cmdline.txt` | `mac.board=512ke-scsi` | `mac.board=plus` |

Both counts include J6, JP1 and C34, which are only needed for [external power through J6](docs/auxiliary-power.md). The board's silkscreen also names the
128K and 512K; those have not been simulated.

**`mac.board=512ke-scsi`** is one of this project's own patches, and has run in an emulator only, with no
disk attached. The kernel in the [release](docs/toolchain.md#6-the-pis-kernel) has it.

This project's patches start from release 0.23.1, follow Aurora68's own conventions for code, commits and documents, and are kept as separate
commits.

## Status

| Step | State |
|---|---|
| Schematic | Done ([PDF](docs/schematic.pdf)). KiCad's electrical check lists 2 harmless errors: two power flags on one net, and none on the auxiliary +5 V |
| Board layout | Done, 4 layers, 84 x 54 mm, V1.0 prototype. KiCad's design check: 0 errors, nothing unconnected, board and schematic match. 6 warnings, all about footprints that differ from KiCad's libraries |
| CPLD pins | The schematic, the pin files and the compiled files agree: [every pin](docs/cpld-pins.md) |
| 512Ke firmware | Compiled: 199.28 MHz in Quartus's worst case. |
| Plus firmware | Compiled: 203.62 MHz |
| Firmware simulation | Both pass: [how they were tested](docs/workbench.md), [comparison with Card P](docs/firmware-comparison.md) |
| Board assembled, or tested in a Macintosh | **No** |

## What is here

| Folder | Contents |
|---|---|
| [`gerbers/`](gerbers) | Gerber and drill files, exported from KiCad 10 |
| [`bom/`](bom/MacPi_V1.0_bom.csv) | the parts list, with the parts each build needs |
| [`docs/`](docs) | the [schematic](docs/schematic.pdf), [the simulation](docs/workbench.md), [the tools](docs/toolchain.md), the [firmware comparison](docs/firmware-comparison.md), the [CPLD pins](docs/cpld-pins.md) and pictures |
| [`cpld/`](cpld/README.md) | both firmwares: source, pin assignments, timing constraints and compiled files |
| [`tests/`](tests) | the testbenches, the script that runs them all, and [the last results](tests/results.txt) |

## How it works

| Part | Job |
|---|---|
| J3, J4 | Reach the 68000's 64 pins |
| U1, EPM240 CPLD | Makes the 68000's bus cycles for the Pi |
| U2-U5, 74LVC16373 | Hold the address and data between the Pi and the Mac |
| U6, U7, SN74CB3T3384 | Bus switches that bring the Mac's 5 V control signals down to 3.3 V |
| U8, AMS1117-3.3 | Makes 3.3 V from the 5 V |
| U9, Z53C80 and U10 | 512Ke build: the SCSI controller, and the supply of its termination |
| J2 | Right-angle 2x20 header; the Pi lies beside the board |

**Taking the bus.** The CPLD holds the 68000 off with /BR alone, because the 68000's /BGACK is tied straight to +5 V. Holding the
Mac's Interrupt button through a reset gives the Mac back to its own 68000.

**SCSI on a 512Ke.** The SCSI chip sits at the address a Plus uses for its own, $580000.

## Fitting it on the Mac

The 68000 stays on the logic board. **Two 1x32 female header strips (2.54 mm) are soldered to its legs, one along each side,** and
the board's J3 and J4 plug into them:

- J3 goes to the 68000's pins 1 to 32, J4 to pins 33 to 64. Match pin 1 before pressing the board down.
- Each strip contact is soldered to one leg. Check for bridges between neighbouring legs before powering up.

## Before you try it

- **Load only the firmware that matches the build.** The chip is the same as on a
  PiStorm Rev B or a MacPi SE card, but [the pins differ](docs/cpld-pins.md).
- **Use only an Aurora68 SD card.**
- **Measure the 68000's clock (pin 15) first.** It goes straight into the CPLD, whose inputs are not made for 5 V.
- **Power the board from one source only.** Normally that is the Mac: leave JP1 open and the Pi's USB power input unconnected. An
  external supply can be used instead, [through J6 or through the Pi](docs/auxiliary-power.md), but only with two header pins left out.
- 512Ke build: R11 to R28 (110 ohm, 0402) must be rated **1/8 W**. A SCSI line held low takes about 70 mW in each.

## Help and feedback

Found a mistake, or have a question? Open an [issue](https://github.com/Builder68/MacPi/issues). Reviews of the schematic, the clip's pinout
and the firmware's timing help the most. For Aurora68 itself, go to [farsonic's repository](https://github.com/farsonic/Aurora68).

## Credits

- [PiStorm](https://github.com/captain-amygdala/pistorm), by [Claude Schwarz](https://github.com/captain-amygdala/pistorm), Niklas Ekstrom and the PiStorm developers: the Rev B
  board this one is based on, the Pi protocol, and the CPLD code the firmware comes from.
- [Aurora68](https://github.com/farsonic/Aurora68), by farsonic: the Macintosh software, and Card P, from which the schematic
  and firmware were adapted.
- max234252's ITXPlus schematic and the PLD Archive's chip files (Porchy, Hkz, Bolle): the basis of the simulated Plus.
- [Kai Robinson](https://github.com/kr239): the Verilog model of the floppy controller used in the simulation.

All of MacPi's changes to the firmware were written by Claude, Anthropic's AI assistant, and no independent expert has reviewed them.

## Licence

| Files | Licence |
|---|---|
| The [schematic](docs/schematic.pdf) and the [Gerber and drill files](gerbers) | [CC BY-NC-SA 4.0](LICENSES/CC-BY-NC-SA-4.0.txt) |
| The firmware (source and compiled), documents, pictures and `mac_plus.v` | [MIT](LICENSES/MIT.txt) |
| The testbenches, test script and test tools | [MPL-2.0](LICENSES/MPL-2.0.txt), as Aurora68 |

A hobby project, not connected with Apple or Raspberry Pi. No warranty of any kind.
