<!-- SPDX-License-Identifier: MIT -->
# The simulation

*The simulation workbench behind MacPi's two firmwares.*

> **No MacPi board has been assembled yet.** Only a real machine can prove that the firmware works. A pass here is permission to
> try, not proof.

In short:

- **The real firmware is tested.** The same source files that Quartus compiles run against a model of the Macintosh Plus's logic board.
- **The Mac's timing comes from its own logic.** The model is built from the equations of the Plus's seven PALs, so the answers and
  chip selects come out of that logic instead of being guessed.
- **The 512Ke is less certain than the Plus.** It uses the Plus's PALs with a different ROM decoder. The 512Ke's own PALs have not been
  modelled.

Related: [the firmware comparison](firmware-comparison.md), [the tools](toolchain.md).

## 1. The workbench

![The simulated Pi drives the firmware under test, which connects through latches to a model of the Mac made of its seven PALs, 68000, RAM, ROM, VIA, serial, SCSI and floppy chips. Automatic checkers watch both sides](bench.png)

*Green is the firmware under test, blue is the Plus's seven PALs and TTL, and grey parts are timed stand-ins for the other chips.*

| Real part | Stand-in | How it behaves |
|---|---|---|
| **Raspberry Pi Zero 2 W** | Aurora68’s order of register steps [1] | 20 ns for each step; the fast-Pi tests start the next access as soon as the firmware allows. |
| **MacPi CPLD (EPM240)** | The real source code | Runs on a 200 MHz clock, with 5 ns added to its outputs. |
| **7 PALs and TTL** | mac_plus.v and the PAL models [2][3] | Made from the PAL equations. Run at 15 and 25 ns. |
| **The Mac’s 68000** | Timed model | Makes E and grants the bus; /BGACK is tied to +5 V in the MacPi runs. A reference 68000 mode checks the checkers themselves. |
| **RAM and ROM** | Timed models | 4 MB of 150 ns RAM; 150 ns ROM, 250 ns in the slow-parts run. |
| **VIA** | Timed model [4] | The slowest 1 MHz MOS part, 395 ns read delay. |
| **SCC** | Timed model | 200 ns read delay, 250 ns in the slow-parts run. |
| **SCSI chip** | Timed model | 100 ns read delay. On the Plus’s own bus for the Plus build, on the board for the 512Ke build. |
| **Floppy controller (IWM)** | iwm.v [5] | The full controller; the bytes it writes are decoded and compared. |

## 2. What happens in one run

| Step | What the workbench does | What it shows |
|---|---|---|
| **1. Start** | Releases reset; the board asks for the bus | The bus is taken without touching /BGACK |
| **2. Overlay and address sweep** | Reads ROM, switches the overlay off, reads in every megabyte | Every address answers |
| **3. RAM against video** | Writes and reads RAM while screen and sound fetch from it | No access is lost and no screen or sound data is wrong |
| **4. VIA** | Accesses starting in all 10 phases of E | Keyboard, mouse and timer timing holds in every phase |
| **5. Serial and SCSI** | Register accesses, and pseudo-DMA reads and writes | No timing rule broken. For the 512Ke build, also that the Mac’s bus stays quiet during SCSI |
| **6. Floppy** | Reads and writes bytes at normal and fast Pi speed | All 18 writes taken; data held long enough |
| **7. Reset while running** | Resets the Mac | The board lets go of the bus and takes it back |
| **8. Stock mode** | Holds Interrupt through a reset | The Mac’s 68000 reads its own ROM; a normal reset gives the bus back to the board |

## 3. The results

All runs of 23 December 2026, from one start of [the test script](toolchain.md#3-running-the-tests). [The full list](../tests/results.txt).

| Run | 512Ke build, 00105501 | Plus build, 00105F01 |
|---|---|---|
| Typical PALs, 15 ns | Pass: 0 failures in 8,451 checks | Pass: 0 in 8,233 |
| PALs at the data-sheet maximum, 25 ns | Pass: 0 in 8,451 | Pass: 0 in 8,233 |
| The clock 25 ns late through the clip | Pass: 0 in 8,451 | Pass: 0 in 8,235 |
| Slow ROM and serial chip, 250 ns | Pass: 0 in 8,451 | Pass: 0 in 8,233 |
| Wrong on purpose: hold cut to 10 ns | Fails, as it must | Fails, as it must |
| Wrong on purpose: three broken PAL equations | All fail, as they must | All fail, as they must |

With three runs of the reference 68000, that is 19 runs and about 200,000 checks: 10 had to pass and 9 had to fail, and all did. Floppy
write data stays 34 ns after the select ends with typical PALs and 24 ns with the slowest; the floppy controller needs 10.

### How the checkers are checked

- **A correct processor must pass.** A reference 68000 with Motorola's timing takes the board's place in the Plus and passes at both PAL speeds.
  With its data hold cut short, it fails.
- **Wrong firmware settings and wrong Macs must fail.** Each firmware also runs with only 10 ns of hold, and against three Macs with one PAL
  equation broken on purpose: a reply that comes too early, data buffers that open too early, and a floppy select that ignores /AS.
- **What was tested is counted.** Accesses start at all ten positions of the E clock, and RAM accesses meet the screen and sound fetches.

The reference 68000 runs in the Plus only. It can't stand in for the 512Ke build, because only the CPLD can reach the SCSI chip on the board. When
tried there with 25 ns PALs, the assumed 512Ke ROM also began to answer for a moment after one RAM read, before the RAM had let go of the data
lines. A real 512Ke makes that read with the same kind of 68000, so the assumed ROM is probably harsher than a real one. The board's own runs show no such overlap.

### The compiled 512Ke logic

The 512Ke firmware was also simulated as Quartus built it, with Quartus's own delays for the slowest chip and 25 ns PALs. Because that is slow, it ran
in parts. Every part gave the same results as the source. The Plus firmware has been simulated as source only.

## 4. What only a real Mac can settle

- **Electrical behaviour:** noise, ringing, the clip's contacts, the SCSI cable, temperature, and differences between chips.
- **The 512Ke's own logic.** That its ROM answers at $580000, even without /AS, is an assumption, chosen as the worst case.
- **The PALs.** The models come from GAL re-creations, not from Apple's own chips.
- **The speed of the real CPLD.** Quartus's figure is a calculation too, and the 512Ke firmware has nothing to spare in it.
- **Complete software.** No System, program or driver has run through this model.

The most useful first measurements would be the 68000's clock (pin 15), /BR and /BG at power-on, and /AS with the floppy controller's
select during a floppy write.

## Sources

| No. | Source |
|---|---|
| [1] | farsonic and contributors. Aurora68, release 0.23.1, 2026. [github.com/farsonic/Aurora68](https://github.com/farsonic/Aurora68) |
| [2] | max234252. ITXPlus MLB schematic, a Macintosh Plus reproduction |
| [3] | PLD Archive (Porchy, Hkz, Bolle). Macintosh Plus PAL and GAL files. Not redistributed |
| [4] | Commodore Semiconductor Group (MOS). 6522 VIA data sheet |
| [5] | Kai Robinson. IWM.v, a re-creation of Apple's floppy controller, 2026. No licence stated; not redistributed. [Thread](https://tinkerdifferent.com/threads/recreating-the-iwm-in-cpld.5846/) |

**Credit and preparation.** The workbench was made by the project that develops MacPi, so it is not independent. Claude, Anthropic's AI
assistant, helped to build it, run the simulations and write this page. No independent expert has reviewed it.
