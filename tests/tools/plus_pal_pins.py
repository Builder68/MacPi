# SPDX-License-Identifier: MPL-2.0
"""Macintosh Plus PALs: JEDEC/EQN files and the net on each DIP pin (ITXPlus MLB schematic, Apple 050-0159-A).

Port names are the net names; active-low nets end in _n. On registered-mode chips pin 1 is the clock port CLK and the
global output-enable pin is OE_n (11 on the 16V8, 13 on the 20V8). 'enable' gives the level of each pin that enables
the outputs; the simulation check holds these pins there except in its output-enable test.
"""
# the fuse maps (.jed) of the PLD Archive's Macintosh Plus set are not included: PLUS_PLD_DIR names their folder
import os
SRC = os.environ.get("PLUS_PLD_DIR", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "pld"))

CHIPS = {
    "tsm": dict(jed="TSM.jed", eqn="TSM.EQN", ref="U1D", apple="TSM", pal="PAL16R4", pins={
        1: "CLK", 2: "C16M", 3: "C8M", 4: "VID_U", 5: "RAM_n", 6: "ROM_n", 7: "AS_n", 8: "UDS_n", 9: "LDS_n",
        11: "OE_n", 12: "CASL_n", 13: "CASH_n", 14: "RAS_n", 15: "TC", 16: "C1M", 17: "C4M", 18: "C2M",
        19: "DTACK_n"}, enable={11: 0}, board={"CLK": "C16M", "C16M": "C16M", "OE_n": "TSEN0"}),
    "bmu1": dict(jed="BMU1.jed", eqn="BMU1.EQN", ref="U2D", apple="BMU1", pal="PAL16L8", pins={
        1: "VA8", 2: "VA7", 3: "VA6", 4: "VCA_n", 5: "L13", 6: "OVERLAY", 7: "A23", 8: "A22", 9: "A21",
        11: "AS_n", 12: "IWM_n", 13: "SCCRD_n", 14: "SCCEN_n", 15: "VPA_n", 16: "ROM_n", 17: "RAM_n",
        18: "VC0", 19: "VC1"}, enable={}, board={}),
    "tsg": dict(jed="TSG.jed", eqn="TSG.EQN", ref="U3D", apple="TSG", pal="PAL16R6", pins={
        1: "CLK", 2: "VPA_n", 3: "A19", 4: "TC", 5: "C4M", 6: "E", 7: "KBD_ACLK", 8: "IPL1_n", 9: "VIAIRQ_n",
        11: "OE_n", 12: "D0", 13: "NC1", 14: "C3_7M", 15: "NC2", 16: "NC3", 17: "KBD_SCLK", 18: "C8M",
        19: "IPL0_n"}, enable={11: 0}, board={"CLK": "C16M", "OE_n": "TSEN2"}),
    "lag": dict(jed="LAG.JED", eqn="LAG.EQN", ref="U1E", apple="LAG", pal="PAL16R8", pins={
        1: "CLK", 2: "VC0", 3: "VC1", 4: "VA3", 5: "C1M", 6: "TC", 7: "VA2", 8: "VA1", 9: "VA0",
        11: "OE_n", 12: "LDPS_n", 13: "VSYNC_n", 14: "HSYNC_n", 15: "VID_U", 16: "H4", 17: "DMA_n",
        18: "RESLIN", 19: "RESNYB"}, enable={11: 0}, board={"CLK": "C16M", "OE_n": "TSEN1"}),
    "asg": dict(jed="ASG.jed", eqn="ASG.EQN", ref="U11E", apple="ASG", pal="PAL16R8", pins={
        1: "CLK", 2: "RDQ0", 3: "RDQ1", 4: "RDQ2", 5: "RDQ3", 6: "RDQ4", 7: "RDQ5", 8: "DMA_n", 9: "TC",
        11: "OE_n", 12: "DMALD_n", 13: "PWM", 14: "S5", 15: "S4", 16: "S3", 17: "S2", 18: "S1", 19: "S0"},
        enable={11: 0}, board={"CLK": "C16MF", "OE_n": "TSEN2 (to GND)"}),
    "cas": dict(jed="CAS.jed", eqn="CAS.EQN", ref="U3E", apple="CAS", pal="PAL20L8", pins={
        1: "A9", 2: "A19", 3: "A20", 4: "A21", 5: "A22", 6: "A23", 7: "C2M", 8: "VID_U", 9: "CASL_n",
        10: "CASH_n", 11: "ROWS", 13: "TSEN2", 14: "RAMSIZE", 15: "ROMCE_n", 16: "OVERLAY", 17: "CAS0L_n",
        18: "CAS0H_n", 19: "CAS1L_n", 20: "CAS1H_n", 21: "SCSI_n", 22: "DACK_n", 23: "AS_n"},
        enable={13: 0}, board={}),
    "bmu2": dict(jed="BMU2.jed", eqn="BMU2.EQN", ref="U2E", apple="BMU2", pal="PAL20R4", pins={
        1: "CLK", 2: "RAM_n", 3: "ROM_n", 4: "VA9", 5: "VA10", 6: "VA11", 7: "L12", 8: "L13", 9: "R_W",
        10: "C2M", 11: "DMA_n", 13: "OE_n", 14: "TSEN0", 15: "RA8", 16: "OE245_n", 17: "VA13", 18: "VA12",
        19: "VCA_n", 20: "VIDOUT_n", 21: "RAM_R_W", 22: "SERVID_n", 23: "DTACK_n"},
        enable={13: 0, 14: 0}, board={"CLK": "C16M", "OE_n": "TSEN0"}),
}
