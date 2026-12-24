<!-- SPDX-License-Identifier: MIT -->
# MacPi CPLD firmware on a Macintosh Plus and 512Ke

*The two untested firmwares of the MacPi board, 00105501 and 00105F01, compared with Aurora68 Card P 0.23.1*

## What is compared here

MacPi lets a Raspberry Pi Zero 2 W do the work of the 68000 processor in a Macintosh Plus or 512Ke. These Macs have no expansion slot, so the board clips over the 68000, which stays in place. A small logic chip on the board, the EPM240 CPLD, turns the Pi’s requests into the signals the Macintosh expects. Its firmware decides whether memory, floppy, SCSI, serial ports, keyboard and mouse are accessed safely and at the right moment.

One board serves both machines. Built for a 512Ke, it also carries a Z53C80 SCSI controller with its termination and a 26-pin header, because the 512Ke has no SCSI. Built for a Plus, those 36 parts are left off and the Plus’s own SCSI chip is used. Each build has its own firmware:

- **MacPi 512Ke build, 00105501:** macpi_512_cpld.v [1]. The Plus firmware with a fourth state machine added for the SCSI chip on the board.
- **MacPi Plus build, 00105F01:** macpi_plus_cpld.v [2]. It takes the bus with /BR and /BG alone and holds address and write data for 50 ns after each access.
- **Card P 0.23.1:** the slot firmware of farsonic’s Aurora68 project [3], made for the Macintosh SE’s expansion slot. It is the design both MacPi firmwares come from, and is here as the reference.

> Status, 23 December 2026: no MacPi board has been assembled, and neither MacPi firmware has run on real hardware. Every result below comes from source code, Quartus or simulation.

Related: [the simulation](workbench.md), [the tools](toolchain.md), [the CPLD’s pins](cpld-pins.md).

## How to read the comparison

All three firmwares are judged for one use: a clip-on board over the 68000 of a Macintosh Plus or 512Ke. Card P was made for a different machine, so a “Caution” in its column is about using it here, not a fault in its design.

### Two PAL speeds

The logic of these Macs sits in small programmable chips called PALs. How fast they react decides how long the floppy and serial chips stay selected after an access ends. The tests use two speeds:

- **15 ns, typical:** a normal part in normal conditions.
- **25 ns, data-sheet maximum:** the slowest an Apple “A”-grade PAL may be, over its whole range of temperature, supply voltage and load.

Between these two, the floppy hold time changes evenly with PAL speed, so other speeds would add nothing. No real Apple PAL has been measured for this page.

### Terms used in the tables

- **S1 to S7:** the half-clock steps of a 68000 bus cycle, about 63.8 ns each at 7.8336 MHz.
- **/AS, /DTACK, /VPA:** /AS starts a bus access; /DTACK ends a normal access; /VPA switches to a slow 6800-style access, used for the VIA.
- **/BR, /BG, /BGACK:** bus request, bus grant and bus grant acknowledge. A 68000 stays off the bus for as long as /BR is held low, without needing /BGACK [5].
- **E clock:** the 783 kHz clock that paces the VIA. The 68000 keeps making it even while off the bus [5].
- **VIA, SCC, IWM, 5380:** the chips for keyboard, mouse and timers (VIA), serial ports (SCC), floppy drive (IWM) and SCSI (5380, or its later version, the 53C80).
- **Pseudo-DMA:** the fast way the Macintosh moves SCSI data, using the chip’s /DACK input instead of /CS.

**Good:** meets what these Macs need.  **Varies:** depends on conditions; no error seen.  **Caution:** misses a specification, fails a test, or does not suit this board.  **Not tested:** no result yet. Cells without a label are plain facts.

## 1. Bus timing

How closely each firmware follows the bus timing of a real 8 MHz 68000 [5]. The two MacPi firmwares use the same bus logic, line for line; the 512Ke firmware only adds to it. Numbers in brackets refer to the sources at the end.

| What is compared | MacPi 512Ke build 00105501 | MacPi Plus build 00105F01 | Card P 0.23.1 |
|---|---|---|---|
| **Clock that runs the logic** | The Pi’s 200 MHz clock | The Pi’s 200 MHz clock | The Pi’s 200 MHz clock |
| **Address ready before /AS** | **Good:** about 61 ns (a 68000 gives at least 30 ns) | **Good:** about 61 ns | **Good:** about 61 ns |
| **When /DTACK is checked** | **Good:** end of S4, like a 68000 | **Good:** end of S4, like a 68000 | **Good:** end of S4, like a 68000 |
| **Is /DTACK synchronised to the logic’s clock first?** | **Good:** yes, two registers | **Good:** yes, two registers | **Good:** yes, two registers |
| **When read data is captured** | **Good:** entering S7, like a 68000 | **Good:** entering S7, like a 68000 | **Good:** entering S7, like a 68000 |
| **Address and write data held after the strobes** | **Good:** 50 ns in the design, 54 ns seen in simulation | **Good:** 50 ns in the design, 54 ns seen in simulation | **Caution:** 30 ns in the design, 34 ns seen in simulation; too short with 25 ns PALs (section 2) |
| **When the Pi may start the next access** | **Good:** after the 50 ns hold | **Good:** after the 50 ns hold | **Good:** after the 30 ns hold |
| **VIA read, time after E rises (Rockwell needs 365 ns, MOS 395 ns) [7][8]** | **Good:** about 412 to 447 ns, enough for both | **Good:** about 412 to 447 ns, enough for both | **Good:** about 412 to 447 ns, enough for both |

## 2. Simulated tests

Each firmware was connected to a model of the Macintosh Plus logic board, built from the equations of its seven PALs [11][12], with models of its memory, VIA, SCC, SCSI and floppy chips [13][14]. The model is stricter than real hardware: a check fails as soon as a data-sheet rule is broken.

The 512Ke firmware ran on the same Plus model, with one change: a ROM that also answers the SCSI address range, as a 512Ke’s is expected to. The 512Ke’s own PALs have not been modelled.

| Test | MacPi 512Ke build 00105501 | MacPi Plus build 00105F01 | Card P 0.23.1 |
|---|---|---|---|
| **Typical PALs (15 ns)** | **Good:** 0 failures in 8,451 checks | **Good:** 0 failures in 8,233 checks | **Good:** 0 failures in 7,577 checks |
| **Floppy write data held after its select ends, 15 ns PALs (10 ns needed) [9]** | **Good:** 34 ns | **Good:** 34 ns | **Good:** 14 ns |
| **PALs at the data-sheet maximum (25 ns)** | **Good:** 0 failures in 8,451 checks | **Good:** 0 failures in 8,233 checks | **Caution:** 18 failures in 7,577 checks, all of them the floppy write hold |
| **Floppy write data held after its select ends, 25 ns PALs (10 ns needed) [9]** | **Good:** 24 ns | **Good:** 24 ns | **Caution:** 4 ns, 6 ns too short |
| **Taking the bus with /BGACK tied to +5 V, as on these Macs** | **Good:** 0 failures; uses /BR and /BG alone | **Good:** 0 failures; uses /BR and /BG alone | **Caution:** pulls /BGACK low (section 4). Its other tests ran without the +5 V tie |
| **Clock reaching the board 25 ns late through the clip, 15 ns PALs** | **Good:** 0 failures | **Good:** 0 failures. At 30 ns it fails | **Good:** passes with its hold raised to 50 ns; not run at 30 ns hold |
| **Slow ROM and serial chips (250 ns), 15 ns PALs** | **Good:** 0 failures | **Good:** 0 failures | **Good:** passes with its hold raised to 50 ns; not run at 30 ns hold |
| **Spare time when read data is captured, 25 ns PALs** | **Good:** RAM 68.5, ROM 331, VIA 44, SCC 270, floppy 76.1 ns. SCSI is in section 5 | **Good:** RAM 68.5, ROM 331, VIA 44, SCC 270, SCSI 570, floppy 76.1 ns | **Good:** RAM 68.5, ROM 331, VIA 44, SCC 275, SCSI 570, floppy 75.9 ns |
| **Stock mode: the Mac starts from its own 68000 and ROM** | **Good:** passes; the SCSI chip is also let go | **Good:** passes | **Not tested:** not part of its Plus runs |
| **The compiled logic, simulated with Quartus’s own delays** | **Good:** same results as the source, at 25 ns PALs | **Not tested:** source code only | **Not tested:** source code only |

## 3. E clock

The VIA only responds in step with E, and that E comes from the Mac’s own 68000. The VIA also controls the ROM overlay used at start-up and the screen and sound page selection [6].

| What is compared | MacPi 512Ke build 00105501 | MacPi Plus build 00105F01 | Card P 0.23.1 |
|---|---|---|---|
| **Where the firmware’s E comes from** | The Mac’s own 68000 | The Mac’s own 68000 | The host’s own 68000 |
| **In step with the VIA** | **Good:** follows the same E as the VIA | **Good:** follows the same E as the VIA | **Good:** follows the same E as the VIA |
| **Effect on keyboard, mouse, timers and overlay** | **Good:** same timing after every start (all 10 E phases tested) | **Good:** same timing after every start (all 10 E phases tested) | **Good:** same timing after every start (all 10 E phases tested) |

## 4. Working beside the 68000

| What is compared | MacPi 512Ke build 00105501 | MacPi Plus build 00105F01 | Card P 0.23.1 |
|---|---|---|---|
| **Written for** | A clip over a 512Ke’s 68000, with SCSI on the board | A clip over a Plus’s 68000 | The Macintosh SE’s expansion slot |
| **Asks the 68000 for the bus** | **Good:** holds /BR low from power-up, waits for /BG and an idle bus | **Good:** holds /BR low from power-up, waits for /BG and an idle bus | **Good:** uses /BR, /BG and /BGACK, as the SE allows |
| **/BGACK, tied straight to +5 V on these Macs [11]** | **Good:** not used at all | **Good:** not used at all | **Caution:** pulls it low. On a clip that wires pin 12 this would short +5 V |
| **CPLD pin 70 on the MacPi board (the SCSI chip’s DRQ)** | **Good:** an input, reads DRQ | **Good:** an unused input | **Caution:** this is its /BGACK output; on a 512Ke build it would pull against the SCSI chip’s DRQ |
| **Bus error (/BERR)** | **Good:** supported; these Macs tie it to +5 V | **Good:** supported; these Macs tie it to +5 V | **Good:** supported; these Macs tie it to +5 V |
| **When the Mac is reset** | **Good:** releases the bus, then takes it again; resets the SCSI chip too | **Good:** releases the bus, then takes it again | **Good:** releases the bus, then asks again |
| **Handing the Mac back to its own 68000** | **Good:** hold Interrupt through a reset, release Reset first. Works with no Pi running | **Good:** hold Interrupt through a reset, release Reset first. Works with no Pi running | **Good:** hold Interrupt through a reset, or by Pi command |

## 5. SCSI

SCSI is where the two MacPi firmwares differ. A Plus has its SCSI chip at address $580000. A 512Ke has nothing there, but its ROM is expected to answer that range, so putting the address on the bus would make the ROM and the board’s SCSI chip drive the data lines together. The 512Ke firmware therefore keeps the address off the Mac’s bus for these accesses and drives the SCSI chip from its own pins. Three resistors on the board (R35 to R37) hold the top address lines where nothing in the Mac answers [10].

| What is compared | MacPi 512Ke build 00105501 | MacPi Plus build 00105F01 | Card P 0.23.1 |
|---|---|---|---|
| **Which SCSI chip is used** | The Z53C80 on the board (U9) | The Plus’s own 5380 | The host’s own 5380; none in a 512Ke |
| **How $580000 to $5FFFFF is handled** | Inside the board, by its own state machine; the Mac’s /AS stays high | An ordinary bus access on the Mac’s bus | An ordinary bus access on the Mac’s bus |
| **Select and address ready before the strobe (test limit 10 ns)** | **Good:** 20 ns | **Good:** set by the Plus itself | **Good:** set by the Plus itself |
| **Strobe length (test limit 150 ns)** | **Good:** 185 ns | **Good:** set by the Plus itself | **Good:** set by the Plus itself |
| **Select and address held after the strobe (test limit 10 ns)** | **Good:** 40 ns | **Good:** no error in simulation | **Good:** no error in simulation |
| **Write data held after the strobe (test limit 25 ns)** | **Good:** 44 ns | **Good:** 54 ns | **Good:** 34 ns |
| **Spare time when SCSI read data is captured** | **Good:** 80 ns at both PAL speeds | **Good:** 580 ns at 15 ns PALs, 570 ns at 25 ns | **Good:** 580 ns at 15 ns PALs, 570 ns at 25 ns |
| **Register and pseudo-DMA reads and writes** | **Good:** all correct, also mixed with RAM accesses from a fast Pi | **Good:** all correct | **Good:** all correct |
| **The SCSI chip’s DRQ signal** | Reported to the Pi in a status bit | Not wired on a Plus; software polls the chip | Not wired on a Plus; software polls the chip |
| **Aurora68 support** | **Varies:** the SCSI code is there and uses the same addresses, but 0.23.1 switches it off when set to a 512Ke. Needs the new setting mac.board=512ke-scsi | **Good:** Aurora68 already uses the Plus’s address for SCSI | **Good:** Aurora68 already uses this address |

Aurora68 already runs SCSI on a real Macintosh SE, and has the Plus’s way of moving SCSI data, which a 512Ke build needs too. It keeps SCSI off for a 512Ke only because an ordinary 512Ke has no SCSI chip [3]. This project’s own copy of Aurora68 adds the setting mac.board=512ke-scsi for a board with the SCSI parts fitted. It has been tried in simulation only, and no disk was read. Without those parts the setting stays mac.board=512ke, and in a Plus mac.board=plus.

## 6. Origin, size and status

| What is compared | MacPi 512Ke build 00105501 | MacPi Plus build 00105F01 | Card P 0.23.1 |
|---|---|---|---|
| **Origin** | Built on the Plus firmware; the changes were written by Claude, Anthropic’s AI assistant [1] | Built on Card P, through this project’s Macintosh SE version [18]; the changes were written by Claude, Anthropic’s AI assistant [2] | farsonic’s Aurora68 project, based on PiStorm [3] |
| **Compiled speed, worst case (Quartus 20.1) [15]** | **Varies:** 199.28 MHz; 200 MHz wanted. Three internal paths are up to 0.018 ns short in the worst case | **Good:** 203.62 MHz; 200 MHz wanted | **Caution:** 99.8 MHz on the larger EPM570; 200 MHz wanted (compiled by this project) |
| **Space used in the CPLD** | **Good:** 209 of 240 logic elements (87%) | **Good:** 157 of 240 logic elements (65%) | **Caution:** 248 logic elements, 8 more than an EPM240 has; fits an EPM570 |
| **Firmware ID (JTAG usercode)** | 00105501 | 00105F01 | None: 0.23.1 has no compiled file |
| **Compiled file** | MacPi_512_CPLD_00105501_untested (.svf and .pof), 22 December 2026 | MacPi_Plus_CPLD_00105F01_untested (.svf and .pof), 21 December 2026 | None in 0.23.1; the source is public [3] |
| **Pi software** | Aurora68 with mac.board=512ke-scsi (not in 0.23.1) | Aurora68 | Aurora68 |
| **Use on a real Macintosh** | **Not tested:** no board assembled yet | **Not tested:** no board assembled yet | **Not tested:** not made for this board |

### About the 199.28 MHz figure

Quartus checks the slowest chip Intel may ship, at 85 °C and the lowest supply voltage. In that case the 512Ke firmware is 0.018 ns short of a 200 MHz clock on three paths inside the CPLD. A typical chip at room temperature is faster. The stock PiStorm firmware reaches about 169 MHz in the same check and runs at 200 MHz [16]. If a 512Ke board ever hangs at random, more so when warm, this is the first thing to suspect.

### Whose work these firmwares build on

- **PiStorm,** by [Claude Schwarz](https://github.com/captain-amygdala/pistorm), Niklas Ekström and the PiStorm developers [4]: the Rev B board, the Pi-to-CPLD protocol and the original CPLD code.
- **Aurora68,** by farsonic and contributors [3]: the Macintosh software and Card P, which introduced bus arbitration, following the host’s E, and 68000-like /DTACK and read timing.
- **Emu68,** by Michal Schulz and contributors [17]: the 68040 emulator Aurora68 is built on.
- **ITXPlus schematic** (max234252) and the **PLD Archive** (Porchy, Hkz, Bolle) [11][12]: the basis of the simulated Plus.
- **Kai Robinson** [13]: the Verilog model of Apple’s IWM floppy controller.

## The differences that matter most

- **The hold time.** On these Macs the PALs make the floppy and serial selects from /AS, so a select ends one PAL delay after /AS does. The floppy chip still needs its data for 10 ns more [9]. MacPi’s 50 ns hold leaves 34 ns with typical PALs and 24 ns at the data-sheet maximum. Card P’s 30 ns leaves 14 ns and 4 ns.
- **The hold costs very little.** In simulation only VIA accesses take longer, by one 8 MHz clock each (48 of 1,278 accesses on the 512Ke build, 48 of 1,285 on the Plus build).
- **/BGACK.** On an SE a card may pull /BGACK low. On a Plus or 512Ke it goes straight to +5 V [11]. Both MacPi firmwares leave it alone and hold the 68000 off with /BR, as the 68000 manual allows [5]. The board also leaves that clip pin (J3 pin 12) unconnected.
- **SCSI for the 512Ke.** Only 00105501 can drive the SCSI chip on the board. It costs 52 logic elements and some speed: 209 elements and 199.28 MHz, against 157 and 203.62 MHz for the Plus firmware.
- **Size and speed.** Both MacPi firmwares fit the EPM240 on the board. Card P 0.23.1 does not.
- **The clock through the clip.** Both MacPi firmwares pass with the clock 25 ns late. The Plus firmware fails at 30 ns; the 512Ke firmware was not run there. The track from the 68000’s pin 15 should stay short.

## What real hardware tells us

MacPi has not run in a real Macintosh, but several of its design choices rest on what others have found on real machines:

| Question | What is known | What it means for the three firmwares |
|---|---|---|
| **Does holding /BR alone keep a 68000 off the bus?** | Yes. Motorola’s manual says so [5], and MicroMac’s Performer accelerator did it on compact Macs [19]. | Both MacPi firmwares use /BR alone. Card P also uses /BGACK, which suits an SE. |
| **Must address and data be held after the strobes?** | Yes. Memory tests on an Amiga expansion card failed without extra hold and passed with it [16]. | MacPi holds 50 ns, Card P 30 ns. |
| **Can a fast Pi disturb an access still in progress?** | Yes. On an Amiga PiStorm, reporting ready early let the Pi change the address too soon [16]. | All three report ready only after the hold time. |
| **Can the original 68000 stay on the board?** | Yes. PiStorm-Retained68000 ran on a real Amiga 500 with its 68000 in place, taking E and /BG as inputs [20]. | All three read E and /BG from the 68000 in the Mac. |

## Before a first test

- **Match the firmware to the build:** 001055nn for a 512Ke build, 00105Fnn for a Plus build. From the schematic and source code, swapping the two should do no harm: SCSI would simply not work. This has not been tried.
- **Load nothing else:** no MacPi_SE_CPLD_* file, no Card P and no other PiStorm firmware. [The pins differ](cpld-pins.md).
- **Use only an Aurora68 SD card.** Emu68’s own card for the original PiStorm can program the CPLD by itself at start-up.
- **Measure the 68000’s clock (pin 15) first.** It goes straight to the EPM240, whose inputs are not made for 5 V.
- **Fit SN74CB3T3384 parts for U6 and U7,** not SN74CB3Q3384A, which lets 5 V through.
- **Power the board from one source only.** Normally that is the Mac: leave JP1 open and the Pi's USB power input unconnected. An
  external supply can be used instead, [through J6 or through the Pi](auxiliary-power.md), but only with two header pins left out.
- **512Ke build:** check that a ribbon plug on J5, under the board, clears the logic board.

## Conclusion

Of the three, only the two MacPi firmwares suit a clip-on board over the 68000 of a Plus or 512Ke. They leave /BGACK alone, and their 50 ns hold passes with PALs at the data-sheet maximum, where Card P’s 30 ns does not. Both fit the EPM240 on the board.

The Plus firmware is the more settled of the two: it meets 200 MHz in Quartus’s worst case and uses the Plus’s own SCSI chip, which Aurora68 already supports. The 512Ke firmware passes the same tests and adds SCSI, but it has almost no spare speed in the worst case, its model uses Plus PALs, and its SCSI chip needs a new Aurora68 setting, mac.board=512ke-scsi, which 0.23.1 does not have. Both stay untested until a board is built and starts a real Macintosh.

## Limits of these results

- **Simulation only.** Nothing here has been measured on a real Plus or 512Ke.
- **The 512Ke is simulated with Plus PALs** and a ROM that answers $400000 to $5FFFFF whatever /AS does. This is an assumption about the 512Ke, not a measurement.
- **The PAL models** come from GAL re-creations in the PLD Archive [12], not from Apple’s own chips.
- **Firmware speed** is not tested by the simulations of the source code, which use a fixed 5 ns output delay. For that, see the Quartus figures and, for the 512Ke firmware, the simulation of its compiled logic. That one covers the slowest chip only, not the fastest.
- **Electrical behaviour** is not covered: signal levels, ringing, clip contacts, supply noise and the SCSI cable.
- **No Macintosh software** has run from start to finish on this model.

## Sources and references

### Firmware

| No. | Source | Used for |
|---|---|---|
| **[1]** | MacPi 512Ke CPLD firmware, ID 00105501, macpi_512_cpld.v, compiled 22 December 2026 (Quartus 20.1, seed 5). MIT licence. Derived from [2]. | The 512Ke build column. |
| **[2]** | MacPi Plus CPLD firmware, ID 00105F01, macpi_plus_cpld.v, compiled 21 December 2026 (Quartus 20.1, seed 5). MIT licence. Derived from [3] and [4]. | The Plus build column. |
| **[3]** | farsonic and contributors. Aurora68, release 0.23.1, 2026: Card P (aurora68_pds.v, MIT) and its documents (MPL-2.0). github.com/farsonic/Aurora68 | The Card P column and the Pi bus sequence. |
| **[4]** | C. Schwarz, N. Ekström and contributors. PiStorm, rtl/pistorm.v, 2021. MIT licence. github.com/captain-amygdala/pistorm | The Pi-to-CPLD protocol and the original CPLD code. |

### Manufacturers’ documents

| No. | Source | Used for |
|---|---|---|
| **[5]** | Motorola. M68000 User’s Manual, M68000UM/AD Rev. 8, 1993. bitsavers.trailing-edge.com | 8 MHz bus timing, E, and holding the bus with /BR alone (section 5.2.1). |
| **[6]** | Apple Computer. Guide to the Macintosh Family Hardware, 2nd ed., 1990. archive.org | Macintosh Plus clocks, memory map and overlay. |
| **[7]** | Rockwell. R6522 VIA, 1987 Controller Products Databook. bitsavers mirror | VIA read delay, 365 ns. |
| **[8]** | Commodore Semiconductor Group (MOS). 6522 VIA data sheet. docs.ampnuts.ru | VIA read delay, 395 ns (used in simulation). |
| **[9]** | Apple Computer. IWM specification, 343-0041-B. archive.org, SWIMDesignDocs | The 10 ns write-data hold. |

### Board, models and tools

| No. | Source | Used for |
|---|---|---|
| **[10]** | MacPi board: schematic and layout, 23 December 2026 (V1.0 prototype). | SCSI wiring, the two builds and the pin list. |
| **[11]** | max234252. ITXPlus MLB schematic (a Macintosh Plus reproduction). | /BGACK and /BERR at +5 V, PAL wiring. |
| **[12]** | PLD Archive (Porchy, Hkz, Bolle). Macintosh Plus PAL and GAL files. | The seven PAL models. Not redistributed. |
| **[13]** | Kai Robinson. IWM.v, a Verilog re-creation of Apple’s IWM, 2026. No licence stated. | Floppy controller. Not redistributed. |
| **[14]** | [tb_card_plus_stock.v](../tests/tb/tb_card_plus_stock.v) and [tb_card_512.v](../tests/tb/tb_card_512.v), adapted from Aurora68’s testbench, December 2026. MPL-2.0. Another version, tb_card_plus.v, was used for some earlier runs and is not in this repository. | All simulation results. |
| **[15]** | Icarus Verilog 14.0 (OSS CAD Suite, github.com/YosysHQ/oss-cad-suite-build); Intel Quartus Prime Lite 20.1. | Simulation; compiled speed and size. |

### Other projects

| No. | Source | Used for |
|---|---|---|
| **[16]** | codewiz. PiStorm pull requests, May to June 2026. MIT licence. PR 87 to 89 | Amiga results on hold time and a fast Pi; the stock firmware’s speed. |
| **[17]** | Michal Schulz and contributors. Emu68, 2026. github.com/michalsc/Emu68 | The emulator Aurora68 is built on. |
| **[18]** | MacPi SE CPLD firmware on a Macintosh SE, December 2026 (this project). | The companion comparison for the Macintosh SE. |
| **[19]** | Bolle. Performer-SE-PL-CL, a re-creation of the MicroMac Performer. github.com/TheRealBolle/Performer-SE-PL-CL | Earlier use of /BR alone on a compact Mac. |
| **[20]** | adamcb. PiStorm-Retained68000, October 2026. MIT licence. github.com/adamcb/PiStorm-Retained68000 | Leaving the original 68000 in place. |

### Credit and preparation

- **Ownership:** each firmware, schematic and model belongs to its authors under the licence shown. “No licence stated” means permission to reuse should not be assumed.
- **Independence:** this comparison was prepared by the MacPi project, so it is not independent.
- **AI assistance:** Claude, Anthropic’s AI assistant, wrote the MacPi firmware’s changes, helped to run the simulations and drafted this page. No independent expert has reviewed the results.
- **Feedback:** corrections, measurements from a real Plus or 512Ke, and reports of a first test are very welcome.
