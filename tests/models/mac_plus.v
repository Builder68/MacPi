// SPDX-License-Identifier: MIT
/*
 * mac_plus.v - the glue logic of a Macintosh Plus main logic board (Apple 050-0159-A, as redrawn in the ITXPlus
 * MLB schematic), built from the seven PAL models (pal_*.v, generated from the PLD Archive fuse maps by
 * tools/jed2v.py) and behavioural models of the TTL around them. Written 14 December 2026.
 *
 * What is here, with the schematic's references:
 *   PALs   U1D TSM, U2D BMU1, U3D TSG, U1E LAG, U11E ASG, U3E CAS, U2E BMU2 (TSEN0-2 tied low: outputs enabled)
 *   U4D    F04: /C16M from the oscillator -> C16M; /DMA -> DMA (the other gates are not needed here)
 *   U1F, U1G  LS393 video/sound address counters: VA0-VA3 on TC, VA4-VA7 on RESNYB, VA8-VA11 on VA7, L12-L13 on
 *          VA11; cleared by RESNYB (VA0-VA3) and RESLIN (the rest). VA12, VA13 come from BMU2.
 *   U4F, U3F, U3G, U4G, U10G  F253 DRAM address muxes, select {VID/~U, C2M}, enabled while DMA is low:
 *          CPU (VID/~U low): C2M low A18,A10..A16,A17,A20 / C2M high A1..A8,A9,A19 (RA0..RA9);
 *          video (VID/~U high): C2M low 1,VA9..VA13,/VIDPG2,1,1,1 / C2M high VA0..VA8,1.
 *          U10G's second half (RA9) is always enabled; while /DMA is low it gives 1.
 *   U2F, U2G  LS257 sound-buffer address muxes, select C2M, enabled while /DMA is low:
 *          C2M low 1,/SNDPG2,/SNDPG2,/SNDPG2,1,/SNDPG2,1,1 / C2M high VA5..VA12 (RA0..RA7); RA8 from BMU2.
 *   U9E, U10E  LS245 between D and the DRAM bus RDQ: /OE = /245OE (BMU2), T/R = RAM_R/~W (the ITXPlus fits
 *          R45 to RAM_R/~W.F or R47 to R/~W; DIR_FROM_RW selects the second).
 *   U21, U10F  LS166 video shift register, loaded by /LDPS, clocked by C16MF: /SERVID into BMU2.
 *   C8MF, C16MF: C8M and C16M through their series resistors (CLKF_NS).
 * Not modelled: the sound counter (U12E, U24 LS161), which only makes the speaker's PWM; the keyboard and mouse.
 * The DRAM, ROM, VIA, SCC, 5380 and IWM are the testbench's (tb/tb_card_plus.v), with its timing checkers.
 *
 * Every PAL output switches TPD_PAL after its inputs (registered ones TCO_PAL after C16M). The TTL delays are
 * typical data-sheet values, each a parameter. This is a timing model of the logic, not of the analogue board.
 */
`timescale 1ns/10ps

module mac_plus #(
    parameter real TPD_PAL = 25.0,     // PAL16L8A/20L8A-class propagation delay (Apple's parts; a GAL-15 is 15)
    parameter real TCO_PAL = 15.0,     // PAL16Rx-A clock to output
    parameter real TPD_F04 = 4.0,
    parameter real TPD_F253 = 7.0,
    parameter real TPD_LS257 = 12.0,
    parameter real TPD_LS245 = 12.0,
    parameter real TEN_LS245 = 25.0,   // LS245 output enable
    parameter real TPD_LS393 = 15.0,
    parameter real CLKF_NS = 2.0,      // C8M -> C8MF, C16M -> C16MF (series resistor and load)
    parameter      RAMSIZE = 1'b1,     // CAS: 1 = banks split on A21 (the ITXPlus's 4 MB; pulled up by R8)
    parameter      ROWS = 1'b1,        // CAS: pulled up by R15
    parameter      DIR_FROM_RW = 0     // 0: LS245 T/R on RAM_R/~W (R45); 1: on the CPU's R/~W (R47)
  ) (
    input  wire        C16M_n,         // the oscillator X1's output (/C16M)
    // the 68000's bus
    input  wire [23:1] A,
    input  wire        AS_n, UDS_n, LDS_n, R_W,
    output wire        DTACK_n, VPA_n, IPL0_n,
    inout  wire [15:0] D,
    input  wire        E,              // from the 68000 (it keeps making E with the bus granted away)
    input  wire        IPL1_n,         // the SCC's /INT
    input  wire        VIAIRQ_n,
    input  wire        KBD_ACLK,
    // clocks
    output wire        C16M, C16MF, C8M, C8MF, C4M, C2M, C1M, C3_7M, TC,
    // DRAM
    output wire        RAS_n, CAS0L_n, CAS0H_n, CAS1L_n, CAS1H_n, RAM_R_W,
    output wire [9:0]  RA,
    inout  wire [15:0] RDQ,
    // selects
    output wire        ROMCE_n, IWM_n, SCCEN_n, SCCRD_n, SCSI_n, DACK_n, RAM_n, ROM_n,
    // from the VIA
    input  wire        OVERLAY, VIDPG2_n, SNDPG2_n,
    // video and DMA (for the testbench's own checks)
    output wire        HSYNC_n, VSYNC_n, VID_U, DMA_n, DMALD_n, LDPS_n, VIDOUT_n, PWM, H4,
    output wire        OE245_n, KBD_SCLK,
    output wire [13:0] VA
  );
  wire lo = 1'b0, hi = 1'b1;

  // ---------------- clocks ----------------
  assign #(TPD_F04) C16M = ~C16M_n;                 // U4D
  assign #(CLKF_NS) C16MF = C16M;
  assign #(CLKF_NS) C8MF = C8M;

  // ---------------- PALs ----------------
  wire CASL_n, CASH_n, L12, L13, VC0, VC1, VCA_n, RESLIN, RESNYB, SERVID_n;
  wire tsg_nc1, tsg_nc2, tsg_nc3;
  wire [5:0] asg_s;

  pal_tsm #(.TPD(TPD_PAL), .TCO(TCO_PAL)) u1d (
    .CLK(C16M), .C16M(C16M), .C8M(C8M), .VID_U(VID_U), .RAM_n(RAM_n), .ROM_n(ROM_n), .AS_n(AS_n),
    .UDS_n(UDS_n), .LDS_n(LDS_n), .OE_n(lo), .CASL_n(CASL_n), .CASH_n(CASH_n), .RAS_n(RAS_n), .TC(TC),
    .C1M(C1M), .C4M(C4M), .C2M(C2M), .DTACK_n(DTACK_n));

  pal_bmu1 #(.TPD(TPD_PAL)) u2d (
    .VA8(VA[8]), .VA7(VA[7]), .VA6(VA[6]), .VCA_n(VCA_n), .L13(L13), .OVERLAY(OVERLAY), .A23(A[23]), .A22(A[22]),
    .A21(A[21]), .AS_n(AS_n), .IWM_n(IWM_n), .SCCRD_n(SCCRD_n), .SCCEN_n(SCCEN_n), .VPA_n(VPA_n), .ROM_n(ROM_n),
    .RAM_n(RAM_n), .VC0(VC0), .VC1(VC1));

  pal_tsg #(.TPD(TPD_PAL), .TCO(TCO_PAL)) u3d (
    .CLK(C16M), .VPA_n(VPA_n), .A19(A[19]), .TC(TC), .C4M(C4M), .E(E), .KBD_ACLK(KBD_ACLK), .IPL1_n(IPL1_n),
    .VIAIRQ_n(VIAIRQ_n), .OE_n(lo), .D0(D[0]), .NC1(tsg_nc1), .C3_7M(C3_7M), .NC2(tsg_nc2), .NC3(tsg_nc3),
    .KBD_SCLK(KBD_SCLK), .C8M(C8M), .IPL0_n(IPL0_n));

  pal_lag #(.TPD(TPD_PAL), .TCO(TCO_PAL)) u1e (
    .CLK(C16M), .VC0(VC0), .VC1(VC1), .VA3(VA[3]), .C1M(C1M), .TC(TC), .VA2(VA[2]), .VA1(VA[1]), .VA0(VA[0]),
    .OE_n(lo), .LDPS_n(LDPS_n), .VSYNC_n(VSYNC_n), .HSYNC_n(HSYNC_n), .VID_U(VID_U), .H4(H4), .DMA_n(DMA_n),
    .RESLIN(RESLIN), .RESNYB(RESNYB));

  pal_asg #(.TPD(TPD_PAL), .TCO(TCO_PAL)) u11e (
    .CLK(C16MF), .RDQ0(RDQ[0]), .RDQ1(RDQ[1]), .RDQ2(RDQ[2]), .RDQ3(RDQ[3]), .RDQ4(RDQ[4]), .RDQ5(RDQ[5]),
    .DMA_n(DMA_n), .TC(TC), .OE_n(lo), .DMALD_n(DMALD_n), .PWM(PWM),
    .S5(asg_s[5]), .S4(asg_s[4]), .S3(asg_s[3]), .S2(asg_s[2]), .S1(asg_s[1]), .S0(asg_s[0]));

  pal_cas #(.TPD(TPD_PAL)) u3e (
    .A9(A[9]), .A19(A[19]), .A20(A[20]), .A21(A[21]), .A22(A[22]), .A23(A[23]), .C2M(C2M), .VID_U(VID_U),
    .CASL_n(CASL_n), .CASH_n(CASH_n), .ROWS(ROWS), .TSEN2(lo), .RAMSIZE(RAMSIZE), .ROMCE_n(ROMCE_n),
    .OVERLAY(OVERLAY), .CAS0L_n(CAS0L_n), .CAS0H_n(CAS0H_n), .CAS1L_n(CAS1L_n), .CAS1H_n(CAS1H_n),
    .SCSI_n(SCSI_n), .DACK_n(DACK_n), .AS_n(AS_n));

  pal_bmu2 #(.TPD(TPD_PAL), .TCO(TCO_PAL)) u2e (
    .CLK(C16M), .RAM_n(RAM_n), .ROM_n(ROM_n), .VA9(VA[9]), .VA10(VA[10]), .VA11(VA[11]), .L12(L12), .L13(L13),
    .R_W(R_W), .C2M(C2M), .DMA_n(DMA_n), .OE_n(lo), .TSEN0(lo), .RA8(RA[8]), .OE245_n(OE245_n),
    .VA13(VA[13]), .VA12(VA[12]), .VCA_n(VCA_n), .VIDOUT_n(VIDOUT_n), .RAM_R_W(RAM_R_W),
    .SERVID_n(SERVID_n), .DTACK_n(DTACK_n));

  wire DMA;
  assign #(TPD_F04) DMA = ~DMA_n;                   // U4D

  // ---------------- LS393 counters (count on the falling edge, cleared while MR is high) ----------------
  reg [3:0] va_lo = 0, va_mid = 0, va_hi = 0; reg [1:0] lc = 0;
  always @(negedge TC or posedge RESNYB)   if (RESNYB === 1'b1) va_lo  <= #(TPD_LS393) 4'd0; else va_lo  <= #(TPD_LS393) va_lo + 4'd1;
  always @(negedge RESNYB or posedge RESLIN) if (RESLIN === 1'b1) va_mid <= #(TPD_LS393) 4'd0; else va_mid <= #(TPD_LS393) va_mid + 4'd1;
  always @(negedge VA[7] or posedge RESLIN) if (RESLIN === 1'b1) va_hi  <= #(TPD_LS393) 4'd0; else va_hi  <= #(TPD_LS393) va_hi + 4'd1;
  always @(negedge VA[11] or posedge RESLIN) if (RESLIN === 1'b1) lc    <= #(TPD_LS393) 2'd0; else lc    <= #(TPD_LS393) lc + 2'd1;
  assign VA[3:0] = va_lo, VA[7:4] = va_mid, VA[11:8] = va_hi;
  assign L12 = lc[0], L13 = lc[1];

  // ---------------- DRAM address muxes ----------------
  wire [1:0] sel = {VID_U, C2M};
  function f253(input [1:0] s, input i0, input i1, input i2, input i3);
    f253 = s == 2'd0 ? i0 : s == 2'd1 ? i1 : s == 2'd2 ? i2 : i3;
  endfunction
  wire [9:0] ra_cpu;                                // F253 outputs (U4F, U3F, U3G, U4G, U10G)
  assign ra_cpu[0] = f253(sel, A[18], A[1], hi,        VA[0]);
  assign ra_cpu[1] = f253(sel, A[10], A[2], VA[9],     VA[1]);
  assign ra_cpu[2] = f253(sel, A[11], A[3], VA[10],    VA[2]);
  assign ra_cpu[3] = f253(sel, A[12], A[4], VA[11],    VA[3]);
  assign ra_cpu[4] = f253(sel, A[13], A[5], VA[12],    VA[4]);
  assign ra_cpu[5] = f253(sel, A[14], A[6], VA[13],    VA[5]);
  assign ra_cpu[6] = f253(sel, A[15], A[7], VIDPG2_n,  VA[6]);
  assign ra_cpu[7] = f253(sel, A[16], A[8], hi,        VA[7]);
  assign ra_cpu[8] = f253(sel, A[17], A[9], hi,        VA[8]);
  assign ra_cpu[9] = f253(sel, A[20], A[19], hi,       hi);
  wire [7:0] ra_snd = C2M ? VA[12:5] : {hi, hi, SNDPG2_n, hi, SNDPG2_n, SNDPG2_n, SNDPG2_n, hi};   // U2F, U2G
  assign #(TPD_F253)  RA[7:0] = (DMA === 1'b0) ? ra_cpu[7:0] : 8'bz;
  assign #(TPD_LS257) RA[7:0] = (DMA_n === 1'b0) ? ra_snd : 8'bz;
  assign #(TPD_F253)  RA[8]   = (DMA === 1'b0) ? ra_cpu[8] : 1'bz;           // during DMA: BMU2's RA8
  assign #(TPD_F253)  RA[9]   = ra_cpu[9];                                    // U10G b: always enabled

  // ---------------- LS245 data buffers ----------------
  wire dir_read = DIR_FROM_RW ? R_W : RAM_R_W;      // T/R high: RDQ (A side) to D (B side)
  wire buf_on;
  assign #(TEN_LS245 - TPD_LS245, 0) buf_on = (OE245_n === 1'b0);
  assign #(TPD_LS245) D   = (buf_on && dir_read === 1'b1) ? RDQ : 16'bz;
  assign #(TPD_LS245) RDQ = (buf_on && dir_read === 1'b0) ? D : 16'bz;

  // ---------------- LS166 video shift register (U21 then U10F: 16 bits, MSB first out of U10F's Q7) -------------
  reg [15:0] vsr = 16'hFFFF;
  always @(posedge C16MF)
    if (LDPS_n === 1'b0) vsr <= #(TPD_LS245) RDQ;          // RDQ15 comes out first
    else                 vsr <= #(TPD_LS245) {vsr[14:0], 1'b1};
  assign SERVID_n = vsr[15];
endmodule
