<!-- SPDX-License-Identifier: MIT -->
# External power

Normally the Mac feeds the board and the Pi, with JP1 open. An external 5 V supply can be used instead. Untested.

**First, leave out the two header pins marked `*`:** J3 pin 14 and J4 pin 49. They are the only link to the Mac's +5 V.

Then use one of these, never both:

- **Option A, through J6:** fit J6 and C34, close JP1, and connect 5 V to J6 (GND, +5V, +5V, GND).
- **Option B, through the Pi:** leave JP1 open and connect 5 V to the Pi's PWR IN port.

> **Never connect an external supply while those two pins are fitted.** It would join that supply to the Mac's own +5 V.
>
> **Switch the Mac and the supply on and off together.** With only one powered, current can leak into the other's chips.

Use a 5.1 V, 2.5 A supply with a short, thick cable. Estimated draw: 0.6 A in normal use, 1.15 A at most, plus any USB or SCSI
devices it powers.
