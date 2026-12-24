<!-- SPDX-License-Identifier: MIT -->
# External power

Normally the Mac feeds the board and the Pi, with JP1 open. An external 5 V supply can feed them instead, in one of two ways:

- **Option A, through J6:** JP1 closed.
- **Option B, through the Pi's USB power input:** JP1 open.

Both are untested.

## For both options

**Leave out the two header pins marked `*`:** J3 pin 14 and J4 pin 49, the 68000's +5 V. They are the only link to the Mac's +5 V.
Keep the ground pins.

## Option A: through J6

1. Fit J6 and C34.
2. Close JP1.
3. Connect 5 V to J6, in the order printed on the board: GND, +5V, +5V, GND.
4. Leave the Pi's USB power input unconnected.

## Option B: through the Pi

1. Leave JP1 open. J6 and C34 are not needed.
2. Connect 5 V to the Pi's USB power input (PWR IN on a Pi Zero 2 W).

The board then gets its 5 V through the Pi. On a Pi 3A+ that includes the Pi's own fuse, which costs some voltage, so option A
suits it better.

## Warnings

- **Never connect an external supply while the two `*` pins are fitted.** It would join that supply to the Mac's own +5 V.
- **Use one option, never both at once.**
- **Switch the Mac and the external supply on and off together,** for example from one power strip. With only one of them powered,
  current can leak into the other's chips, and the Mac may not start.

## The supply

Calculated for a Pi Zero 2 W, not measured:

| | Normal use | Disk access | Worst case |
|---|---|---|---|
| 512Ke build, with SCSI | 0.6 A | 0.7 A | 1.15 A |
| Plus build | 0.55 A | 0.55 A | 0.75 A |

USB devices, and SCSI devices powered from the ribbon cable, come on top. Use a **5.1 V, 2.5 A supply** and a short, thick cable:
24 AWG or better, 1 m or less. A thin cable can lose half a volt.

On a 512Ke build, measure the 5 V across C14 during a long disk copy. It should stay above 4.75 V.
