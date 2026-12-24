<!-- SPDX-License-Identifier: MIT -->
# MacPi CPLD firmware (untested)

> **Untested: simulated only, never run on hardware.** For the EPM240T100C5 on the MacPi board and no other. The pins are close to
> those of a PiStorm Rev B, but not the same: [every pin](../docs/cpld-pins.md).

| Build | File | For | SHA-256 |
|---|---|---|---|
| 512Ke | [`MacPi_512_CPLD_00105501_untested.svf`](512/build/MacPi_512_CPLD_00105501_untested.svf) | JTAG programmers | `ca70d24f367f018444fb093c1109734927ec57151cdd1d09a4836cbc734ac250` |
| 512Ke | [`MacPi_512_CPLD_00105501_untested.pof`](512/build/MacPi_512_CPLD_00105501_untested.pof) | Quartus Programmer | `0254dc7c7de3bf55fb0ce524dfd1ad7246bde2e29856568ffc6b8ec4c208fbb0` |
| Plus | [`MacPi_Plus_CPLD_00105F01_untested.svf`](plus/build/MacPi_Plus_CPLD_00105F01_untested.svf) | JTAG programmers | `d610deb9c39a09f34aca650656b09192178ff3c1419b34b73250f8aa2add8a8e` |
| Plus | [`MacPi_Plus_CPLD_00105F01_untested.pof`](plus/build/MacPi_Plus_CPLD_00105F01_untested.pof) | Quartus Programmer | `feea7b6c0b1050e6baabaa1ec572e4854503ad1590830c76b0a4eeed97afbc80` |

## Which firmware fits which board

| Board | Firmware | Aurora68 kernel |
|---|---|---|
| MacPi V1.0, 512Ke build | `00105501` | This project's test kernel, `mac.board=512ke-scsi` |
| MacPi V1.0, Plus build | `00105F01` | 0.23.1 or the test kernel, `mac.board=plus` |

The board and the firmware have their own version numbers. A changed firmware file always gets a new ID.

## About these files

- **The name** is `<Board>_CPLD_<ID>_<state>`. The ID is the CPLD's JTAG usercode, which Aurora68's kernel prints at start:
  `001055nn` for a 512Ke build, `00105Fnn` for a Plus build. The state is `untested` (simulated only), `beta` (runs on
  hardware, under test) or `release`.
- **`.svf`** is for JTAG programmers that play SVF files (100 kHz, 3.3 V, with verify); **`.pof`** is for the Quartus Programmer.
- **The Plus file** also carries the name of the MacPi Plus, an earlier board with the same pins for everything the two share.

| | 512Ke build, 00105501 | Plus build, 00105F01 |
|---|---|---|
| Source | [`512/macpi_512_cpld.v`](512/macpi_512_cpld.v) | [`plus/macpi_plus_cpld.v`](plus/macpi_plus_cpld.v) |
| Pin assignments, in the [release](https://github.com/Builder68/MacPi/releases) | `MacPi_512_CPLD_pins.qsf` | `MacPi_Plus_CPLD_pins.qsf` |
| Compiled, Quartus Prime Lite 20.1 | 22 December 2026, seed 5 | 21 December 2026, seed 5 |
| Logic elements | 209 of 240 | 157 of 240 |
| Speed, worst case; 200 MHz needed | 199.28 MHz, 0.018 ns short on three paths | 203.62 MHz |

## Firmware on the wrong build

From the schematic and source only; none of this has been tried on hardware.

| Build | Firmware | Expected |
|---|---|---|
| 512Ke | 512Ke, `001055nn` | Normal: the board's own SCSI chip |
| Plus | Plus, `00105Fnn` | Normal: the Plus's own SCSI chip |
| Plus | 512Ke | SCSI looks empty; no two chips drive one line |
| 512Ke | Plus | R30 to R34 keep the board's SCSI chip off; no two chips drive one line |

It is derived from Aurora68's Card P, which comes from the PiStorm's CPLD code. **All of MacPi's changes to it were written by Claude,
Anthropic's AI assistant,** and no independent expert has reviewed them. The copyright notices and the MIT licence are in
[LICENSES/MIT.txt](../LICENSES/MIT.txt).
