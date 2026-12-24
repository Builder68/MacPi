<!-- SPDX-License-Identifier: MIT -->
# Changelog

Newest first. The first version that works in a real Macintosh will lose the word "prototype".

## V1.0 prototype, 23 December 2026

Not assembled, not tested on hardware.

- One board for the Macintosh Plus and 512Ke, clipped over the 68000.
- 512Ke build: Z53C80 SCSI controller, 2.85 V active termination and a 26-pin header.
- Optional auxiliary +5 V input: J6, JP1 and C34.
- CPLD firmware 00105501 for the 512Ke build and 00105F01 for the Plus build. Both compiled and simulated.
- Tests for both firmwares, with one script that runs them all.
