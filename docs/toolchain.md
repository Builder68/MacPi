<!-- SPDX-License-Identifier: MIT -->
# The tools

*How MacPi's CPLD firmware goes from source code to a programming file, and how to run the tests. 23 December 2026.*

> **Nothing here has run on a real Mac yet.** For what the tests cover, see [the simulation](workbench.md).

## 1. The path

| Step | Tool | What must be true before the next step |
|---|---|---|
| 1. Board | KiCad 10 | Every CPLD pin in the firmware's pin file matches the board |
| 2. Test | Icarus Verilog | Every run gives the result expected of it, including the runs that must fail |
| 3. Compile | Quartus Prime Lite 20.1 | The compiled pins match the pin file, and the timing report has been read |
| 4. Name | – | The file gets an ID and a state: [the firmware page](../cpld/README.md) |

## 2. The tools

| Tool | What it does here | Cost |
|---|---|---|
| [Icarus Verilog](https://steveicarus.github.io/iverilog/) 14.0 (development version) | `iverilog` turns the firmware and the simulated Mac into one program; `vvp` runs it | Free |
| Python 3 | Makes the PAL models, and the copies with planted faults | Free |
| Quartus Prime Lite 20.1 (Intel) | Compiles for the EPM240T100C5, checks the speed, and writes the `.svf` and `.pof` files | Free |
| [KiCad](https://www.kicad.org/) 10 | Schematic, board, Gerbers, and the design checks | Free |

Icarus Verilog comes with the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build).

## 3. Running the tests

Two things are not included, because they are other people's work:

- **The PLD Archive's Macintosh Plus files:** `TSM.jed`, `BMU1.jed`, `TSG.jed`, `LAG.JED`, `ASG.jed`, `CAS.jed` and `BMU2.jed`, in one folder.
- **`iwm.v`,** by Kai Robinson: ask its author through [the thread](https://tinkerdifferent.com/threads/recreating-the-iwm-in-cpld.5846/).

Then, from the top of this repository:

```bash
tests/run.sh /path/to/the/jed/files /path/to/iwm.v
```

It makes the PAL models, runs everything six at a time, and ends with a line that counts the unexpected results. That should be 0. Add
`512` or `plus` at the end to test one firmware. A full run took 11 minutes on an eight-core Mac, with `JOBS=8`. [The last results](../tests/results.txt).

To check that the compiled files are complete, compare this with the [firmware page](../cpld/README.md):

```bash
shasum -a 256 cpld/*/build/*_untested.*
```

## 4. The settings of a run

| Setting | Meaning |
|---|---|
| `TPD_PAL`, `TCO_PAL` | How fast the Mac's PALs react: 15 and 10 ns are typical, 25 and 15 ns the data-sheet maximum |
| `LAG` | How late the 68000's clock reaches the board through the clip |
| `HOLD_TICKS` | How long address and data stay after an access, in steps of 5 ns. MacPi: 10 (50 ns) |
| `ROM_TACC`, `SCC_TRD` | How slow the ROM and the serial chip are |
| `MASTER` | A reference 68000 takes the board's place, to test the test |

## 5. Compiling

Open a new Quartus project in `cpld/512/` or `cpld/plus/` with the `.qsf` there; it names the chip, the pins, the source and the timing file. Quartus
places the logic differently for each starting number ("seed"). Seed 5 was chosen for both.

| Figure | 512Ke build, 00105501 | Plus build, 00105F01 |
|---|---|---|
| Speed, worst case; 200 MHz needed | 199.28 MHz | 203.62 MHz |
| Logic elements | 209 of 240 | 157 of 240 |

This is Quartus's calculation for the slowest allowed chip, not a measurement.

## 6. The Pi's kernel

A 512Ke build needs a kernel that knows `mac.board=512ke-scsi`, which Aurora68 0.23.1 does not. This project's release carries one, built from
the branch `macpi-se` of [Builder68/MacPi_SE](https://github.com/Builder68/MacPi_SE). It is a test build that has run in the QEMU emulator only,
and replaces `kernel8.img` on a working Aurora68 0.23.1 card. A Plus build uses `mac.board=plus`, which 0.23.1 already has.

## 7. Preparation

Claude, Anthropic's AI assistant, wrote MacPi's changes to the firmware, and helped to run the tools and write this page. No independent expert has reviewed it.
