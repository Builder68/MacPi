MacPi 512Ke CPLD firmware, ID 00105501, compiled 22 December 2026 with Quartus Prime Lite 20.1 from ../macpi_512_cpld.v (seed 5)
For the EPM240T100C5 on the MacPi board, 512Ke build (all parts fitted). A Plus build uses MacPi_Plus_CPLD_00105F01. Never program a MacPi_SE_CPLD_* file here.

MacPi_512_CPLD_00105501_untested.svf   programming file for JTAG (100 kHz, 3.3 V, with verify)
MacPi_512_CPLD_00105501_untested.pof   the same for the Quartus Programmer
MacPi_512_CPLD_00105501.pin            the pinout it was compiled with
MacPi_512_CPLD_00105501.sta.summary    timing; 209 of 240 logic elements

Timing: 199.28 MHz in Quartus's slow model (slowest chip, 85 C, lowest supply), 0.018 ns short of the 200 MHz clock on three
internal paths; the best of the placements tried. The stock PiStorm firmware reaches about 169 MHz in the same model and runs at 200 MHz.
If a board hangs at random, and more so when warm, suspect this first.

Simulated as source and as Quartus's fitted netlist with Quartus's delays: the same results.

Untested: never run on hardware.
