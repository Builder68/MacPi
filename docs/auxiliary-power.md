<!-- SPDX-License-Identifier: MIT -->
# Auxiliary power

Normally the Mac feeds the board and the Pi, and **JP1 stays open**. The board can instead take +5 V from a supply of its own,
through J6. This is untested.

1. **Leave out the two header pins marked `*`:** J3 pin 14 and J4 pin 49, the 68000's +5 V. They are the only link to the Mac's +5 V.
2. Fit J6 and C34, and close JP1.
3. Connect 5 V to J6, in the order printed on the board: GND, +5V, +5V, GND.

> **Never close JP1 while those two pins are fitted.** It would join your supply to the Mac's own +5 V. Also, don't leave the board
> powered while the Mac is off: its signals could then feed current into the Mac's chips.
