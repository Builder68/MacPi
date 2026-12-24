// SPDX-License-Identifier: MPL-2.0
/*
 * tb_card_plus.v - the MacPi Plus board's CPLD (macpi_512_cpld.v) on a Macintosh Plus, through a clip on the Plus's 68000.
 * Written 14 December 2026, from tb_card_bbu.v (the same card against the SE's gate array).
 *
 * The board is models/plus/mac_plus.v: the Plus's seven PALs, as generated from their fuse maps by
 * tools/jed2v.py (TSM, BMU1, TSG, LAG, ASG, CAS, BMU2), and the TTL around them (the DRAM address muxes, the
 * video counters, the LS245 data buffers, the video shift register). tb/tb_plus_board.v checks that board on
 * its own (video and sound timing and addresses). Nothing of the Plus's timing is re-modelled here: /DTACK,
 * /VPA, C8M, C2M, E's clock, /RAS, /CAS, RAM R/W, the 245s' enable, the ROM, SCC, IWM, 5380 and VIA selects
 * all come out of the PAL models.
 *
 * The card sits on a clip over the 68000 (default arbitration mode): it sees
 * the 68000's CLK (C8MF) LAG ns late, the 68000's E, and takes the bus with /BR, /BG, /BGACK; the 68000 stays on
 * the board, three-stated, and keeps making E. What is different from the SE:
 *  - no /BERR at all (the 68000's /BERR is tied to +5 V): every address answers with /DTACK or /VPA, so a cycle
 *    cannot stall; the card's lack of a bus time-out does not matter here. A read in each of the 16 megabytes
 *    is checked to end.
 *  - the overlay is the VIA's PA4 (an input after reset, pulled up: overlay on), cleared by writing the VIA;
 *    PA6 and PA3 choose the video and sound pages.
 *  - the ROM's /OE is A17 (ITXPlus) and its /CE comes from CAS: it drives D whenever its address is on the bus.
 *  - the SCC's /RD is BMU1's /SCCRD through an RC (220 ohm, 470 pF: SCC_RC ns of delay); its /WR is /LDS.
 *  - the 5380: /CS = CAS's /SCSI ($580000, A9 low), /DACK ($580200, A9 high), /IOR = /UDS, /IOW = /LDS, its
 *    DRQ not connected (pseudo-DMA by polling).
 *  - the IWM on C8M (mode $1F), /DEV = BMU1's /IWM ($DFE1FF + n x $200), on D0-D7.
 *  - RAM: two banks of 1M x 16 (the ITXPlus's 4 MB, RAMSIZE = 1), RA0-RA9 through the F253s and the 245s
 *    between D and RDQ, shared with the video and sound fetches.
 * What is modelled here (each a parameter, each the worst case of its part where one is known): the card's
 * 74LVC16373 latches (4 ns) and the Pi (as in tb_card_bbu.v); DRAM (150 ns parts: tRAS, tRP, tRAC, tCAC, tRAH,
 * tCAH, tDH, data written at the later of /CAS and /WE); ROM (ROM_TACC from /CE or the address); the VIA (as in
 * tb_card_bbu.v, CS1 = /A20 through the F04, /CS2 = /VMA, RS = A9-A12); the SCC (read data SCC_TRD after its /RD;
 * a reset when /RD and /WR are low together); the 5380 (read data 100 ns after /IOR with /CS or /DACK; writes
 * taken on /IOW's rise); the IWM (iwm.v, by path: it carries no licence and stays outside the repository).
 * A reference 68000 (MASTER=1), clocked by C8MF as the Plus's own is, calibrates the checkers.
 *
 * Checked continuously: /AS falls while the board's C8M is high (S2); every /RAS low >= tRAS, every precharge
 * >= tRP; RA stable tRAH after /RAS and tCAH after /CAS of every access; DRAM write data valid when it is
 * written and held tDH; no contention on D or on RDQ; every video and sound fetch reads the word in RAM (the
 * shift register and the sound counters load clean data, whatever the card does); the card's address and
 * write data held HOLD_NS after the strobes; the read latch closes after the data is valid (the margin is
 * printed per device); the VIA's setup and hold; the SCC's address through its strobes; the IWM's write
 * data held 10 ns after /DEV rises. Coverage: the phase of the RAM cycle /AS falls in (eight C16M phases, video
 * and CPU slots) and the E phase each VIA cycle starts in (all ten).
 */
`timescale 1ns/10ps

module lvc_half #(parameter real TPD = 4.0) (input [7:0] d, input le, input oe_n, output [7:0] q);
  reg [7:0] l = 8'h00;
  always @(*) if (le) l = d;
  assign #(TPD) q = oe_n ? 8'bz : l;
endmodule

module tb_plus;
  parameter real LAG = 2.0;               // the 68000's CLK (C8MF) to the card's M68K_CLK through the clip, ns
  parameter real PI_HALF = 2.5;           // the Pi's GPCLK0: 2.5 = 200 MHz, 5.0 = 100 MHz
  parameter MASTER = 0;                   // 0: the card; 1: the reference 68000 (checker calibration)
  parameter real REF_TAS = 30.0;          // reference 68000: /AS after C8M rises (MC68000-8: 60 max)
  parameter real REF_DOH = 30.0;          // reference 68000: write data held after S0 begins (its strobes rose 40 ns into S7)
  parameter real VIA_TCDR = 395.0;
  parameter integer C8M_STAGES = 3;
  parameter integer HOLD_TICKS = 10;     // as in the patched CPLD: 50 ns at 200 MHz (4 = 40 ns at 100 MHz)
  parameter real TCO = 5.0;               // the CPLD's clock-to-output and the bus switch on /AS
  parameter real TPD_PAL = 25.0;          // the Plus's combinational PALs (16L8A/20L8A: 25 ns; a GAL15 is 15)
  parameter real TCO_PAL = 15.0;          // its registered PALs
  parameter real ROM_TACC = 150.0;
  parameter real SCC_RC = 70.0;           // /SCCRD to the SCC's /RD pin (220 ohm, 470 pF to the 1.4 V threshold)
  parameter real SCC_TRD = 200.0;         // SCC read data valid after its /RD falls
  parameter real IWM_TDV = 150.0;
  parameter integer DIR_FROM_RW = 0;      // the 245s' T/R on RAM_R/~W (R45, Apple) or on R/~W (R47)
  localparam real TRAS = 150.0, TRP = 100.0, TRAC = 150.0, TCAC = 75.0, TRAH = 15.0, TCAH = 25.0, TDH = 25.0;
  localparam real IWM_TDH = 10.0;
  localparam real HOLD_NS = 30.0;

  // ---------------- clocks ----------------
  reg c16m_n = 1; always #31.915 c16m_n = ~c16m_n;      // X1: 15.6672 MHz
  reg pclk = 0; always #(PI_HALF) pclk = ~pclk;
  wire c16m, c16mf, c8m, c8mf, c4m, c2m, c1m, c37m, tc;
  wire c8m_card; assign #(LAG) c8m_card = c8mf;
  reg [3:0] ecnt = 0; reg e68 = 0;                        // E from the Plus's 68000 (on its CLK, C8MF)
  always @(negedge c8mf) begin
    ecnt <= (ecnt == 9) ? 4'd0 : ecnt + 4'd1;
    if (ecnt == 9) e68 <= #20 1'b0; else if (ecnt == 5) e68 <= #20 1'b1;
  end

  // ---------------- the bus ----------------
  tri1 as_n, uds_n, lds_n, rw, vma_n, br_n, bgack_n, reset_n, berr_n;   // R73, R74 pull /AS and /BR up; /BGACK: below
  tri1 [23:1] a;
  tri  [15:0] d;
  tri  [15:0] rdq;
  tri  [2:0] fc;
  wire dtack_n, vpa_n, ipl0_n;
  reg  por = 1; assign reset_n = por ? 1'b0 : 1'bz;
  reg  ipl2_sw = 0;                                       // programmer's Interrupt switch (active high here -> /IPL2 low)
`ifndef BGACK_5V
  wire bg_n; assign #100 bg_n = MASTER ? 1'b1 : br_n;
`else   // as the Plus is (20 December 2026): /BGACK straight to +5 V, and a 68000 that grants three clocks after /BR, never in a reset
  wire bg_n; reg [2:0] br_cnt = 3'd0;
  always @(posedge c8mf) br_cnt <= (reset_n !== 1'b1 || br_n !== 1'b0) ? 3'd0 : (br_cnt < 3'd3) ? br_cnt + 3'd1 : br_cnt;
  assign #70 bg_n = (MASTER != 0) || (br_cnt != 3'd3);
`endif

  // ---------------- the Plus ----------------
  wire ras_n, cas0l_n, cas0h_n, cas1l_n, cas1h_n, ramrw; wire [9:0] ra;
  wire romce_n, iwm_n, sccen_n, sccrd_n, scsi_n, dack_n, ram_n, rom_n;
  wire hs_n, vs_n, vid_u, dma_n, dmald_n, ldps_n, vidout_n, pwm, h4, oe245_n, kbd_sclk; wire [13:0] va;
  wire overlay, vidpg2_n, sndpg2_n;
  mac_plus #(.TPD_PAL(TPD_PAL), .TCO_PAL(TCO_PAL), .DIR_FROM_RW(DIR_FROM_RW)) mb (
    .C16M_n(c16m_n), .A(a), .AS_n(as_n), .UDS_n(uds_n), .LDS_n(lds_n), .R_W(rw), .DTACK_n(dtack_n), .VPA_n(vpa_n),
    .IPL0_n(ipl0_n), .D(d), .E(e68), .IPL1_n(1'b1), .VIAIRQ_n(1'b1), .KBD_ACLK(1'b1),
    .C16M(c16m), .C16MF(c16mf), .C8M(c8m), .C8MF(c8mf), .C4M(c4m), .C2M(c2m), .C1M(c1m), .C3_7M(c37m), .TC(tc),
    .RAS_n(ras_n), .CAS0L_n(cas0l_n), .CAS0H_n(cas0h_n), .CAS1L_n(cas1l_n), .CAS1H_n(cas1h_n), .RAM_R_W(ramrw),
    .RA(ra), .RDQ(rdq), .ROMCE_n(romce_n), .IWM_n(iwm_n), .SCCEN_n(sccen_n), .SCCRD_n(sccrd_n), .SCSI_n(scsi_n),
    .DACK_n(dack_n), .RAM_n(ram_n), .ROM_n(rom_n), .OVERLAY(overlay), .VIDPG2_n(vidpg2_n), .SNDPG2_n(sndpg2_n),
    .HSYNC_n(hs_n), .VSYNC_n(vs_n), .VID_U(vid_u), .DMA_n(dma_n), .DMALD_n(dmald_n), .LDPS_n(ldps_n),
    .VIDOUT_n(vidout_n), .PWM(pwm), .H4(h4), .OE245_n(oe245_n), .KBD_SCLK(kbd_sclk), .VA(va));

  // ---------------- the card ----------------
  tri [15:0] pi_d;
  reg [1:0] pi_a = 0; reg pi_rd = 0, pi_wr = 0; reg [15:0] pi_dv = 0; reg pi_doe = 0;
  assign pi_d = pi_doe ? pi_dv : 16'bz;
  wire txn, iplz, pi_reset, fan_pwm, led_act;
  wire la0, la8, la16, la24, la_oe_n, ldru, ldrl, ldr_oe_n, ldwu, ldwl, ldw_oe_n;
  tri1 as_card;
  tri1 sc_cs_n, sc_dack_n, sc_ior_n, sc_iow_n, sc_rst_n;   // R30-R34: 10k pull-ups to +3V3 on MacPi 512
  wire sc_a0, sc_a1, sc_a2;
  reg  sc_drq = 1'b0;
  macpi_512_cpld #(
`ifndef SLOT_ONLY
    .STOCK_BITS(1),
`endif
    .C8M_STAGES(C8M_STAGES), .HOLD_TICKS(HOLD_TICKS)) dut (
    .PI_TXN_IN_PROGRESS(txn), .PI_IPL_ZERO(iplz), .PI_A(pi_a), .PI_CLK(pclk), .PI_RESET(pi_reset),
    .PI_RD(pi_rd), .PI_WR(pi_wr), .PI_D(pi_d),
    .LTCH_A_0(la0), .LTCH_A_8(la8), .LTCH_A_16(la16), .LTCH_A_24(la24), .LTCH_A_OE_n(la_oe_n),
    .LTCH_D_RD_U(ldru), .LTCH_D_RD_L(ldrl), .LTCH_D_RD_OE_n(ldr_oe_n),
    .LTCH_D_WR_U(ldwu), .LTCH_D_WR_L(ldwl), .LTCH_D_WR_OE_n(ldw_oe_n),
    .M68K_CLK(c8m_card === 1'b1), .M68K_FC(fc), .M68K_AS_n(as_card), .M68K_UDS_n(uds_n), .M68K_LDS_n(lds_n), .M68K_RW(rw),
    .M68K_DTACK_n(dtack_n), .M68K_BERR_n(berr_n), .M68K_VPA_n(vpa_n), .M68K_E(e68 === 1'b1), .M68K_VMA_n(vma_n),
    .M68K_IPL_n({!ipl2_sw, 1'b1, ipl0_n}), .M68K_RESET_n(reset_n), .M68K_BR_n(br_n),
`ifndef NO_BGACK
    .M68K_BGACK_n(bgack_n),
`endif
    .M68K_BG_n(bg_n),
    .M68K_SCSI_DRQ(sc_drq),
    .SCSI_CS_n(sc_cs_n), .SCSI_DACK_n(sc_dack_n), .SCSI_IOR_n(sc_ior_n), .SCSI_IOW_n(sc_iow_n),
    .SCSI_A0(sc_a0), .SCSI_A1(sc_a1), .SCSI_A2(sc_a2), .SCSI_RESET_n(sc_rst_n),
`ifndef SLOT_ONLY              // the Beta FW (PiStorm-RevB-PDS) has none of these
    .SLOT_PWR(1'b1), .FAN_PWM(fan_pwm), .FAN_TACH(1'b1),
`endif
    .LED_ACT(led_act));
  wire own_w = dut.bus_enable && !MASTER;
  assign #(TCO) as_n = (MASTER == 0 && own_w) ? as_card : 1'bz;
  wire [15:0] la_q, la2_q, lw_q, lr_q;
  lvc_half ua1l(pi_d[7:0],  la0,  la_oe_n, la_q[7:0]);
  lvc_half ua1h(pi_d[15:8], la8,  la_oe_n, la_q[15:8]);
  lvc_half ua2l(pi_d[7:0],  la16, la_oe_n, la2_q[7:0]);
  lvc_half ua2h(pi_d[15:8], la24, 1'b1,    la2_q[15:8]);
  lvc_half uwl(pi_d[7:0],  ldwl, ldw_oe_n, lw_q[7:0]);
  lvc_half uwh(pi_d[15:8], ldwu, ldw_oe_n, lw_q[15:8]);
  lvc_half url(d[7:0],  ldrl, ldr_oe_n, lr_q[7:0]);
  lvc_half urh(d[15:8], ldru, ldr_oe_n, lr_q[15:8]);
  assign a = {la2_q[7:0], la_q[15:1]};
  assign d = lw_q;
  assign pi_d = lr_q;
  wire card_drv_d = (ldw_oe_n === 1'b0);
  wire card_drv_a = (la_oe_n === 1'b0);

  // ---------------- the reference 68000 (MASTER=1) ----------------
  reg r_oe = 0, r_as = 1, r_uds = 1, r_lds = 1, r_rw = 1, r_doe = 0;
  reg [23:1] r_a = 0; reg [15:0] r_d = 0;
  assign as_n = r_oe ? r_as : 1'bz;
  assign uds_n = r_oe ? r_uds : 1'bz;
  assign lds_n = r_oe ? r_lds : 1'bz;
  assign rw = r_oe ? r_rw : 1'bz;
  assign a = r_oe ? r_a : 23'bz;
  assign d = r_doe ? r_d : 16'bz;

  // ---------------- counters ----------------
  integer errors = 0, checks = 0;
  task fail(input [8*96-1:0] msg); begin errors = errors + 1; if (errors < 40) $display("FAIL %t: %0s", $time, msg); end endtask
  reg chk = 0;
  // a bit driven two ways (x), as opposed to one nobody drives (z): a byte read leaves the other lane floating
  function has_x(input [15:0] v); integer q; begin has_x = 0; for (q = 0; q < 16; q = q + 1) if (v[q] === 1'bx) has_x = 1; end endfunction

  // ---------------- DRAM: two banks of 1M words, row at /RAS, column at /CAS ----------------
  reg [15:0] mem [0:2097151];
  realtime t_ras_f = 0, t_ras_r = -1000, t_cas_f = 0, t_ra_chg = 0, t_rdq_chg = 0, t_a_chg = 0, t_d_chg = 0, t_dhi_chg = 0, t_dlo_chg = 0;
  realtime min_ras_low = 1.0e9, min_ras_high = 1.0e9, ra_su_ras = 1.0e9, ra_su_cas = 1.0e9, wr_su_min = 1.0e9;
  integer runts = 0, rah_bad = 0, rah_bad_idle = 0, ram_acc_cpu = 0, ram_acc_vid = 0, vid_bad = 0, vid_loads = 0;
  reg [9:0] dr_row, dr_col; reg ra_moved = 0; reg cpu_slot = 0; reg ras_cas_seen = 0;
  always @(a) t_a_chg = $realtime;
  always @(d) t_d_chg = $realtime;
  always @(d[15:8]) t_dhi_chg = $realtime;
  always @(rdq) t_rdq_chg = $realtime;
  always @(negedge ras_n) begin
    t_ras_f = $realtime; dr_row = ra; ra_moved = 0; cpu_slot = (vid_u === 1'b0);
    if ($realtime - t_ra_chg < ra_su_ras && chk) ra_su_ras = $realtime - t_ra_chg;
    if (chk && $realtime - t_ras_r < min_ras_high) min_ras_high = $realtime - t_ras_r;
    if (chk && $realtime - t_ras_r < TRP) begin checks = checks + 1; fail("RAS precharge shorter than tRP"); end
  end
  always @(posedge ras_n) begin
    t_ras_r = $realtime;
    if (chk && !ras_cas_seen && ra_moved) rah_bad_idle = rah_bad_idle + 1;
    if (chk) begin
      checks = checks + 1;
      if ($realtime - t_ras_f < min_ras_low) min_ras_low = $realtime - t_ras_f;
      if ($realtime - t_ras_f < TRAS) begin runts = runts + 1; $display("FAIL %t: RAS low only %0.1f ns (tRAS %0.0f)", $time, $realtime - t_ras_f, TRAS); errors = errors + 1; end
    end
  end
  wire casl = (cas0l_n === 1'b0) || (cas1l_n === 1'b0);
  wire cash = (cas0h_n === 1'b0) || (cas1h_n === 1'b0);
  wire cas_any = casl || cash;
  wire bank1 = (cas1l_n === 1'b0) || (cas1h_n === 1'b0);
  always @(negedge ras_n) ras_cas_seen = 0;
  always @(ra) begin
    if (ras_n === 1'b0 && $realtime > t_ras_f && $realtime - t_ras_f < TRAH) ra_moved = 1;
    if (chk && cas_any && ras_n === 1'b0 && $realtime > t_cas_f && $realtime - t_cas_f < TCAH) begin checks = checks + 1; fail("RA changed within tCAH of CAS"); end
    t_ra_chg = $realtime;
  end
  wire [20:0] dr_idx = {bank1, dr_row, dr_col};
  reg [15:0] dq_word; reg dq_valid = 0, dq_rd = 0; realtime t_dq_valid = 0;
  always @(posedge cas_any) if (ras_n === 1'b0) begin : cas_fall
    t_cas_f = $realtime; dr_col = ra; ras_cas_seen = 1;
    if ($realtime - t_ra_chg < ra_su_cas && chk) ra_su_cas = $realtime - t_ra_chg;
    if (vid_u === 1'b0 && dma_n !== 1'b0) ram_acc_cpu = ram_acc_cpu + 1; else ram_acc_vid = ram_acc_vid + 1;
    if (chk) begin checks = checks + 1; if (ra_moved) begin rah_bad = rah_bad + 1; fail("RA changed within tRAH of RAS (an access)"); end end
    if (ramrw !== 1'b0) begin
      dq_rd = 1; dq_valid = 0;
      #(TCAC);
      if ($realtime - t_ras_f < TRAC) #(TRAC - ($realtime - t_ras_f));
      if (cas_any && dq_rd) begin dq_word = mem[dr_idx]; dq_valid = 1; t_dq_valid = $realtime; end
    end
  end
  always @(negedge cas_any) begin dq_rd = 0; dq_valid = 0; end
  // a write: the data is taken at the later of /CAS and /WE falling (early write or a late write), held tDH
  wire dram_we = (ras_n === 1'b0) && cas_any && (ramrw === 1'b0);
  reg [15:0] wr_word; reg wr_l, wr_h; reg [20:0] wr_idx;
  always @(posedge dram_we) begin : dram_write
    realtime tw;
    tw = $realtime; dq_rd = 0; dq_valid = 0;
    wr_l = casl; wr_h = cash; wr_word = rdq; wr_idx = {bank1, dr_row, dr_col};
    if (chk) begin
      checks = checks + 1;
      if ($realtime - t_rdq_chg < wr_su_min) wr_su_min = $realtime - t_rdq_chg;
      if ((wr_h && ^rdq[15:8] === 1'bx) || (wr_l && ^rdq[7:0] === 1'bx)) fail("DRAM write: RDQ not valid (x or z) when written");
    end
    #(TDH);
    if (chk) begin checks = checks + 1; if (t_rdq_chg > tw) fail("DRAM write: RDQ changed within tDH"); end
    if (wr_h) mem[wr_idx][15:8] = wr_word[15:8];
    if (wr_l) mem[wr_idx][7:0] = wr_word[7:0];
  end
  wire dram_drive = dq_rd && cas_any && (ramrw !== 1'b0);
  assign rdq = dram_drive ? (dq_valid ? dq_word : 16'hBAD1) : 16'bz;
  always @(rdq) if (chk && has_x(rdq) && dram_drive) begin checks = checks + 1; fail("contention on RDQ"); end
  // every video and sound fetch loads the word in RAM (no 245 driving RDQ into it, no early load)
  always @(posedge c16mf) if (ldps_n === 1'b0 && chk) begin
    vid_loads = vid_loads + 1; checks = checks + 1;
    if (!(dq_valid && rdq === dq_word)) begin vid_bad = vid_bad + 1; if (vid_bad < 5) fail("video load: RDQ not the RAM's word"); end
  end
  integer snd_loads = 0;
  always @(posedge c8mf) if (chk && dmald_n === 1'b0) begin
    checks = checks + 1; snd_loads = snd_loads + 1;
    if (!(dq_valid && rdq === dq_word)) fail("sound load: RDQ not the RAM's word");
  end

  // ---------------- 512Ke ROM (U6/U7, 64K x 16, NO CAS PAL!): /CE = BMU1's /ROM && !A23, /OE = A17 ----------------
  // On a 512Ke (unlike a Plus), $580000 has A23..A21=010 and A17=0, so driving $580000 onto A would assert rom_on!
  wire rom_on = (rom_n === 1'b0) && (a[23] === 1'b0) && (a[17] === 1'b0);
  reg rom_valid = 0; realtime t_rom_valid = 0; integer rom_gen = 0, rom_done = 0;
  always @(rom_on or a[16:1]) begin rom_gen = rom_gen + 1; rom_valid = 0; rom_done <= #(ROM_TACC) rom_gen; end
  always @(rom_done) if (rom_done == rom_gen && rom_on) begin rom_valid = 1; t_rom_valid = $realtime; end
  assign d = rom_on ? (rom_valid ? {a[8:1], ~a[8:1]} : 16'hBAD2) : 16'bz;

  // ---------------- the VIA (U20): CS1 = /A20 (F04), /CS2 = /VMA, RS = A9-A12, PH2 = E ----------------
  reg [7:0] via_r [0:15]; reg [7:0] ora = 8'h00, ddra = 8'h00; reg [7:0] vq; reg vdrive = 0, v_sel_rise = 0;
  realtime t_sel_chg = 0; integer via_cycles = 0; realtime via_min_setup = 1.0e9, via_min_wsetup = 1.0e9;
  wire a20_n; assign #4 a20_n = ~a[20];
  wire via_sel = (a20_n === 1'b1) && (vma_n === 1'b0);
  assign overlay  = ddra[4] ? ora[4] : 1'b1;                // PA4, PA6, PA3: pulled up while inputs
  assign vidpg2_n = ddra[6] ? ora[6] : 1'b1;
  assign sndpg2_n = ddra[3] ? ora[3] : 1'b1;
  always @(negedge reset_n) begin ddra = 8'h00; ora = 8'h00; end
  always @(a20_n or vma_n or a[12:9]) begin
    t_sel_chg = $realtime;
    if (chk && e68 && v_sel_rise && !(vma_n === 1'b1)) begin checks = checks + 1; fail("VIA select or RS changed while E high"); end
  end
  function [7:0] via_read(input [3:0] r); via_read = (r == 4'd1 || r == 4'd15) ? ora : (r == 4'd3) ? ddra : via_r[r]; endfunction
  assign d[15:8] = vdrive ? vq : 8'bz;
  always @(posedge e68) begin
    v_sel_rise = via_sel;
    if (via_sel) begin
      via_cycles = via_cycles + 1;
      if ($realtime - t_sel_chg < via_min_setup) via_min_setup = $realtime - t_sel_chg;
      if (chk) begin checks = checks + 1; if ($realtime - t_sel_chg < 180.0) fail("VIA select/RS setup < 180 ns before E rose"); end
      if (rw === 1'b1) begin vdrive = 1; vq = 8'hC3; #(VIA_TCDR); vq = via_read(a[12:9]); end
    end
  end
  always @(negedge e68) begin
    if (v_sel_rise && via_sel && rw === 1'b0) begin
      if ($realtime - t_dhi_chg < via_min_wsetup) via_min_wsetup = $realtime - t_dhi_chg;
      if (chk) begin checks = checks + 1; if ($realtime - t_dhi_chg < 300.0) fail("VIA write data setup < 300 ns before E fell"); end
      case (a[12:9]) 4'd1, 4'd15: ora = d[15:8]; 4'd3: ddra = d[15:8]; default: via_r[a[12:9]] = d[15:8]; endcase
    end
    v_sel_rise = 0;
    #10 vdrive = 0;
  end

  // ---------------- the SCC (U17): /CE = /SCCEN, /RD = /SCCRD through the RC, /WR = /LDS ----------------
  reg [7:0] scc_r [0:3]; integer scc_resets = 0, scc_acc = 0;
  realtime t_scc_st = 0, scc_min_asu = 1.0e9, scc_min_dsu = 1.0e9, scc_min_rec = 1.0e9, t_scc_end = -1.0e6, scc_min_dsu_f = 1.0e9;
  realtime t_scc_valid = 0; reg scc_valid = 0;
  wire sccrdf_n; assign #(SCC_RC) sccrdf_n = sccrd_n;
  wire scc_rd = (sccrdf_n === 1'b0) && (sccen_n === 1'b0);
  wire scc_wr = (lds_n === 1'b0) && (sccen_n === 1'b0);
  wire scc_any = scc_rd || scc_wr;
  always @(posedge scc_any) begin
    t_scc_st = $realtime; scc_acc = scc_acc + 1;
    if ($realtime - t_a_chg < scc_min_asu) scc_min_asu = $realtime - t_a_chg;
    if ($realtime - t_scc_end < scc_min_rec) scc_min_rec = $realtime - t_scc_end;
  end
  always @(posedge scc_wr) if (!scc_rd && $realtime - t_dhi_chg < scc_min_dsu_f) scc_min_dsu_f = $realtime - t_dhi_chg;
  always @(posedge scc_rd) begin scc_valid = 0; #(SCC_TRD); if (scc_rd && !scc_wr) begin scc_valid = 1; t_scc_valid = $realtime; end end
  always @(posedge scc_wr) if (scc_rd) scc_resets = scc_resets + 1;
  always @(posedge scc_rd) if (scc_wr) scc_resets = scc_resets + 1;
  always @(a[2:1]) if (chk && scc_any) begin checks = checks + 1; fail("SCC A/B or D/C changed during its strobe"); end
  reg scc_wr_was = 0; always @(scc_wr or scc_rd) if (scc_wr || scc_rd) scc_wr_was = scc_wr && !scc_rd;
  always @(negedge scc_any) begin
    t_scc_end = $realtime;
    if (scc_wr_was) begin
      if ($realtime - t_dhi_chg < scc_min_dsu) scc_min_dsu = $realtime - t_dhi_chg;
      scc_r[a[2:1]] = d[15:8];
    end
    scc_valid = 0;
  end
  assign d[15:8] = (scc_rd && !scc_wr) ? (scc_valid ? scc_r[a[2:1]] : 8'h3C) : 8'bz;

  // ---------------- MacPi 512 onboard Z53C8003VSG (U9): driven directly by CPLD Bank-2 pins on PLUS_D[15:8] --------
  reg [7:0] ncr_r [0:7]; reg [7:0] dma_out = 8'h00, dma_in_last = 8'h00; integer dma_rd = 0, dma_wr = 0, ncr_rd = 0, ncr_wr = 0, sc_rst_cnt = 0;
  wire [2:0] sc_addr_bus = {sc_a2, sc_a1, sc_a0};
  wire ncr_sel = (sc_cs_n === 1'b0) || (sc_dack_n === 1'b0);
  wire ncr_ior = ncr_sel && (sc_ior_n === 1'b0) && (sc_rst_n === 1'b1);
  wire ncr_iow = ncr_sel && (sc_iow_n === 1'b0) && (sc_rst_n === 1'b1);
  reg ncr_valid = 0; realtime t_ncr_valid = 0, ncr_hold_min = 1.0e9, t_iow_r = -1.0e6; reg ncr_watch = 0; reg [7:0] ncr_wb;
  realtime t_sc_sel = 0, t_sc_strb = 0, sc_su_min = 1.0e9, sc_pw_min = 1.0e9, sc_ah_min = 1.0e9, t_sc_strb_r = -1.0e6;
  reg sc_ah_watch = 0;
  always @(negedge sc_rst_n) sc_rst_cnt = sc_rst_cnt + 1;
  always @(sc_cs_n or sc_dack_n or sc_addr_bus) begin
    if (chk && sc_cs_n === 1'b0 && sc_dack_n === 1'b0) begin checks = checks + 1; fail("53C80: /CS and /DACK asserted together"); end
    if (chk && (sc_ior_n === 1'b0 || sc_iow_n === 1'b0)) begin checks = checks + 1; fail("53C80: /CS, /DACK or A2..A0 changed while /IOR or /IOW low"); end
    if (sc_ah_watch) begin
      sc_ah_watch = 0;
      if ($realtime - t_sc_strb_r < sc_ah_min) sc_ah_min = $realtime - t_sc_strb_r;
      if (chk) begin checks = checks + 1; if ($realtime - t_sc_strb_r < 10.0) fail("53C80: /CS, /DACK or A2..A0 held < 10 ns after strobe rose"); end
    end
    t_sc_sel = $realtime;
  end
  always @(negedge sc_ior_n or negedge sc_iow_n) if (chk) begin
    checks = checks + 1;
    if (sc_ior_n === 1'b0 && sc_iow_n === 1'b0) fail("53C80: /IOR and /IOW asserted together");
    if (!ncr_sel) fail("53C80: /IOR or /IOW fell without /CS or /DACK");
    if (as_n === 1'b0 || la_oe_n === 1'b0) fail("53C80: motherboard /AS or LTCH_A_OE_n active during local 53C80 cycle");
    if (a[23:21] !== 3'b111) fail("53C80: PLUS_A[23:21] not pulled to 3'b111 during local 53C80 cycle");
    if ($realtime - t_sc_sel < sc_su_min) sc_su_min = $realtime - t_sc_sel;
    if ($realtime - t_sc_sel < 10.0) fail("53C80: /CS, /DACK or A2..A0 setup < 10 ns before strobe fell");
    t_sc_strb = $realtime;
  end
  always @(posedge sc_ior_n or posedge sc_iow_n) if (chk) begin
    checks = checks + 1;
    if ($realtime - t_sc_strb < sc_pw_min) sc_pw_min = $realtime - t_sc_strb;
    if ($realtime - t_sc_strb < 150.0) fail("53C80: /IOR or /IOW pulse width < 150 ns");
    t_sc_strb_r = $realtime;
    sc_ah_watch = 1;
  end
  always @(posedge ncr_ior) begin ncr_valid = 0; #100; if (ncr_ior) begin ncr_valid = 1; t_ncr_valid = $realtime; end end
  always @(negedge ncr_ior) begin
    if (chk && ldru === 1'b1) begin checks = checks + 1; fail("53C80: read latch still open when /IOR rose"); end
    if (ncr_valid) begin if (sc_dack_n === 1'b0) begin dma_rd = dma_rd + 1; dma_out = dma_out + 8'h11; end else ncr_rd = ncr_rd + 1; end
    ncr_valid = 0;
  end
  reg ncr_w_dack; reg [2:0] ncr_w_reg;
  always @(posedge ncr_iow) begin ncr_w_dack = (sc_dack_n === 1'b0); ncr_w_reg = sc_addr_bus; end
  always @(negedge ncr_iow) begin                         // taken on /IOW's rise
    if (ncr_w_dack) begin dma_wr = dma_wr + 1; dma_in_last = d[15:8]; end
    else begin ncr_wr = ncr_wr + 1; ncr_r[ncr_w_reg] = d[15:8]; end
    t_iow_r = $realtime; ncr_watch = 1; ncr_wb = d[15:8];
  end
  always @(d[15:8]) begin
    if (ncr_watch) begin ncr_watch = 0; if ($realtime - t_iow_r < ncr_hold_min) ncr_hold_min = $realtime - t_iow_r;
      if (chk) begin checks = checks + 1; if ($realtime - t_iow_r < 25.0) fail("53C80: write data held < 25 ns after /IOW rose"); end
    end
    t_dhi_chg = $realtime;
  end
  assign d[15:8] = ncr_ior ? (ncr_valid ? (sc_dack_n === 1'b0 ? dma_out : ncr_r[sc_addr_bus]) : 8'h99) : 8'bz;

  // ---------------- the IWM (on J9 for the ITXPlus; on the board in a Plus): FCLK = C8MF ----------------
  integer iwm_acc = 0, iwm_first_miss = 0;
`ifdef NO_IWM
  wire iwm_rd_drive = 1'b0;
  always @(d[7:0]) t_dlo_chg = $realtime;
`else
  tri  [7:0] iwm_d;
  reg  rddata = 1'b1;
  wire [3:0] iwm_ph; wire iwm_en1_n, iwm_en2_n, iwm_wrreq_n, iwm_wrdata;
  iwm u_iwm (.FCLK(c8mf), .RESET_n(reset_n), .DEV_n(iwm_n), .A(a[12:9]), .D(iwm_d), .RDDATA(rddata),
    .SENSE(1'b1), .PHASE(iwm_ph), .ENBL1_n(iwm_en1_n), .ENBL2_n(iwm_en2_n), .WRREQ_n(iwm_wrreq_n), .WRDATA(iwm_wrdata));
  assign iwm_d = (rw === 1'b0) ? d[7:0] : 8'bz;
  reg iwm_valid = 0;
  always @(negedge iwm_n) begin iwm_valid = 0; #(IWM_TDV); if (iwm_n === 1'b0) iwm_valid = 1; end
  always @(posedge iwm_n) iwm_valid = 0;
  wire iwm_rd_drive = (iwm_n === 1'b0) && (rw === 1'b1) && (a[9] === 1'b0);
  assign d[7:0] = iwm_rd_drive ? (iwm_valid ? iwm_d : 8'hB5) : 8'bz;
  integer iwm_devs = 0, iwm_wcaps = 0;
  realtime t_dev_r = -1.0e6, iwm_asu_min = 1.0e9, iwm_dsu_min = 1.0e9, iwm_hold_drv = 1.0e9, iwm_hold_val = 1.0e9;
  reg iwm_wcyc = 0, iwm_watch_drv = 0, iwm_watch_val = 0; reg [7:0] iwm_wbyte = 0;
  always @(negedge iwm_n) begin
    iwm_devs = iwm_devs + 1; iwm_watch_drv = 0; iwm_watch_val = 0;
    if ($realtime - t_a_chg < iwm_asu_min) iwm_asu_min = $realtime - t_a_chg;
    iwm_wcyc = (rw === 1'b0);
  end
  always @(posedge iwm_n) begin
    t_dev_r = $realtime;
    if (iwm_wcyc && a[9] === 1'b1) begin
      iwm_wcaps = iwm_wcaps + 1; iwm_wbyte = d[7:0];
      if ($realtime - t_dlo_chg < iwm_dsu_min) iwm_dsu_min = $realtime - t_dlo_chg;
      iwm_watch_drv = 1; iwm_watch_val = 1;
    end
  end
  always @(d[7:0]) begin
    if (iwm_watch_drv) begin
      iwm_watch_drv = 0;
      if ($realtime - t_dev_r < iwm_hold_drv) iwm_hold_drv = $realtime - t_dev_r;
      if (chk) begin checks = checks + 1; if ($realtime - t_dev_r < IWM_TDH) fail("IWM write data not held 10 ns after /DEV rose"); end
    end
    if (iwm_watch_val && ^d[7:0] !== 1'bx && d[7:0] !== iwm_wbyte) begin
      iwm_watch_val = 0;
      if ($realtime - t_dev_r < iwm_hold_val) iwm_hold_val = $realtime - t_dev_r;
    end
    t_dlo_chg = $realtime;
  end
  localparam real CELL = 2042.5;
  reg [7:0] flux_bytes [0:15]; integer flux_n = 0; reg flux_go = 0;
  always @(posedge flux_go) begin : flux
    integer fi, fb;
    for (fi = 0; fi < flux_n; fi = fi + 1)
      for (fb = 7; fb >= 0; fb = fb - 1)
        if (flux_bytes[fi][fb]) begin rddata = 1'b0; #500.0 rddata = 1'b1; #(CELL - 500.0); end
        else #(CELL);
    flux_go = 0;
  end
  realtime wr_t [0:1023]; integer wr_tn = 0; reg wr_rec = 0;
  always @(iwm_wrdata) if (wr_rec && wr_tn < 1024) begin wr_t[wr_tn] = $realtime; wr_tn = wr_tn + 1; end
`endif

  // ---------------- /AS against the board's clock, holds, contention, read margins ----------------
  // the RAM cycle's phase: C16M rising edges since /RAS last fell (0-7), and whether it is a video slot
  integer ph = 0; always @(posedge c16m) ph = ph + 1; always @(negedge ras_n) ph = 0;
  realtime t_c8r = 0, as_off_min = 1.0e9, as_off_max = 0, t_as_r = -1.0e6, t_ds_r = -1.0e6;
  realtime hold_a_min = 1.0e9, hold_d_min = 1.0e9;
  always @(posedge c8m) t_c8r = $realtime;
  integer ph_hist [0:15]; integer e_hist [0:9]; integer as_in_s3 = 0, stale_dtack = 0, i;
  initial for (i = 0; i < 16; i = i + 1) begin ph_hist[i] = 0; if (i < 10) e_hist[i] = 0; end
  always @(negedge as_n) if (chk) begin
    checks = checks + 1;
    ph_hist[(ph & 7) + (vid_u === 1'b1 ? 8 : 0)] = ph_hist[(ph & 7) + (vid_u === 1'b1 ? 8 : 0)] + 1;
    if ($realtime - t_c8r < as_off_min) as_off_min = $realtime - t_c8r;
    if ($realtime - t_c8r > as_off_max) as_off_max = $realtime - t_c8r;
    if (dtack_n === 1'b0) stale_dtack = stale_dtack + 1;
    if (c8m !== 1'b1) begin as_in_s3 = as_in_s3 + 1; fail("AS fell while the board's C8M was low (S3)"); end
  end
  always @(posedge as_n) t_as_r = $realtime;
  always @(posedge uds_n or posedge lds_n) t_ds_r = $realtime;
  // the address held after /AS rose: the first change of any kind, the release to the pull-ups included
  // (from /AS, which the bus switch delays TCO in this model, and from the strobes, which it does not: the
  //  CPLD's HOLD_TICKS counts from its strobes, so that is what the check holds it to)
  reg awatch = 0; realtime hold_arel_min = 1.0e9, hold_arel_ds_min = 1.0e9;
  always @(posedge as_n) if (card_drv_a || r_oe) awatch = 1;
  always @(negedge as_n) awatch = 0;
  always @(a) begin
    if (awatch) begin
      awatch = 0;
      if (chk && $realtime - t_as_r < hold_arel_min) hold_arel_min = $realtime - t_as_r;
      if (chk && $realtime - t_ds_r < hold_arel_ds_min) hold_arel_ds_min = $realtime - t_ds_r;
    end
    if (chk && a !== 23'bz && !(^a === 1'bx) && $realtime - t_as_r < hold_a_min && $realtime > t_as_r && (card_drv_a || r_oe))
      hold_a_min = $realtime - t_as_r;
  end
  reg prev_rw_w = 0; always @(negedge as_n) prev_rw_w = (rw === 1'b0);
  realtime hold_drv_min = 1.0e9, t_dsw = 0; reg dwatch = 0;
  always @(negedge as_n) dwatch = 0;
  always @(posedge uds_n or posedge lds_n) if (prev_rw_w && (card_drv_d || r_doe) && !dwatch) begin dwatch = 1; t_dsw = $realtime; end
  always @(d) if (dwatch) begin
    dwatch = 0;
    if (chk && $realtime - t_dsw < hold_drv_min) hold_drv_min = $realtime - t_dsw;
    if (chk) begin checks = checks + 1; if ($realtime - t_dsw < HOLD_NS) fail("write data no longer driven 30 ns after the strobes rose"); end
  end
  always @(d) if (chk && prev_rw_w && (card_drv_d || r_doe) && ^d !== 1'bx && $realtime > t_ds_r && $realtime - t_ds_r < hold_d_min && as_n === 1'b1)
    hold_d_min = $realtime - t_ds_r;
  wire buf_rd = (oe245_n === 1'b0) && ((DIR_FROM_RW ? rw : ramrw) === 1'b1);
  always @(d) if (chk && has_x(d) && (card_drv_d || r_doe || buf_rd || rom_on || vdrive || scc_rd || ncr_ior || iwm_rd_drive)) begin
    checks = checks + 1; fail("contention on D");
  end
  // the read latch closes: how long the byte lanes read had been unchanged (each device drives a placeholder
  // until its data is valid, so this is the data's valid time)
  realtime m_ram = 1.0e9, m_rom = 1.0e9, m_via = 1.0e9, m_scc = 1.0e9, m_ncr = 1.0e9, m_iwm = 1.0e9;
  // (a placeholder still on the bus when the latch closes counts as -1: the data was not there at all; the test
  //  data never uses the placeholders' values)
  task margin(input integer kind); realtime m; begin
    case (kind)
      0: begin m = (d === 16'hBAD1) ? -1.0 : $realtime - t_d_chg; if (m < m_ram) m_ram = m; end
      1: begin m = (d === 16'hBAD2) ? -1.0 : $realtime - t_d_chg; if (m < m_rom) m_rom = m; end
      2: begin m = (d[15:8] === 8'hC3) ? -1.0 : $realtime - t_dhi_chg; if (m < m_via) m_via = m; end
      3: begin m = (d[15:8] === 8'h3C) ? -1.0 : $realtime - t_dhi_chg; if (m < m_scc) m_scc = m; end
      4: begin m = (d[15:8] === 8'h99) ? -1.0 : $realtime - t_dhi_chg; if (m < m_ncr) m_ncr = m; end
      5: begin m = (d[7:0] === 8'hB5) ? -1.0 : $realtime - t_dlo_chg; if (m < m_iwm) m_iwm = m; end
    endcase
  end endtask
  // /DTACK taken a clock before a 68000 would take it: the card opens its read latch on a C8M falling edge (as it
  // sees C8M, LAG and its synchroniser late) by which /DTACK had fallen, but /DTACK fell after the board's own
  // falling edge less the 68000's 20 ns setup. The card then closes the latch a clock earlier than a 68000 would
  realtime t_dtf = 0, t_c8f = 0, t_c8f_prev = 0; integer dtack_early = 0;
  always @(negedge dtack_n) t_dtf = $realtime;
  always @(negedge c8m) begin t_c8f_prev = t_c8f; t_c8f = $realtime; end
  always @(posedge ldru) if (chk && MASTER == 0 && vma_n !== 1'b0) begin
    if (t_dtf > t_c8f - 20.0) dtack_early = dtack_early + 1;      // (the card's view of C8M lags < 64 ns)
  end
  // the cost of the hold: a C8M rising edge that the card's S0 had to let pass because its hold count had not run
  // out yet (each one makes that cycle a C8M clock longer); and the bus cycles the card ran
`ifdef BGACK_5V
  always @(bgack_n) if (bgack_n === 1'b0) begin checks = checks + 1; fail("the card pulls /BGACK low: on a Plus it is tied to +5 V"); end
  integer takes = 0;
  always @(posedge own_w) begin takes = takes + 1; checks = checks + 1;
    if (br_n !== 1'b0 || bg_n !== 1'b0 || reset_n !== 1'b1) fail("the card drives the bus without /BR and /BG low, or in a reset"); end
  always @(posedge br_n) if (own_w === 1'b1) begin checks = checks + 1; fail("/BR let go while the card drives the bus"); end
`endif
`ifdef SLOT_ONLY
  wire still_holding = !dut.hold_over;
`else
  wire still_holding = dut.txn_delay != 0;
`endif
  integer s0_extra = 0, s0_extra_vpa = 0, card_cycles = 0; reg was_vpa = 0;
  always @(posedge pclk) if (MASTER == 0 && chk) begin
    if (dut.state == 4'd7) was_vpa = 1;                 // S_VPA: a 6800 (VIA) cycle, which ends on E, not on C8M
    if (dut.state == 4'd0) was_vpa = 0;
    if (dut.state == 4'd6 && dut.c8m_rising && still_holding) begin
      s0_extra = s0_extra + 1; if (was_vpa) s0_extra_vpa = s0_extra_vpa + 1;
    end
    if (dut.state == 4'd5) card_cycles = card_cycles + 1;
  end
  integer cur_kind = -1;
  always @(negedge ldru) if (chk && cur_kind >= 0 && MASTER == 0) margin(cur_kind);

  // ---------------- the Pi ----------------
  real gpio_ns = 20.0; real poll_ns = 20.0;
  task reg_write(input [1:0] r, input [15:0] v); begin
    pi_doe = 1; pi_dv = v; pi_a = r; #(gpio_ns) pi_wr = 1; #(gpio_ns) pi_wr = 0; #(gpio_ns) pi_dv = 0; pi_a = 0;
  end endtask
  task txn_wait(input real limit_ns, output ok); real n; begin
    ok = 1; n = 0;
    while (txn === 1'b1 && n < limit_ns) begin #(poll_ns); n = n + poll_ns; end
    if (txn === 1'b1) ok = 0;
  end endtask
  task status_write(input [15:0] v); begin reg_write(3, v); pi_doe = 0; #(gpio_ns); end endtask
  task status_read(output [15:0] v); begin
    pi_doe = 0; pi_a = 3; #20 pi_rd = 1; #80 v = pi_d; pi_rd = 0; pi_a = 0; #20;
  end endtask
  reg ok;
  task c_write(input [23:0] ad, input [15:0] v, input byte_); begin
    reg_write(0, byte_ ? {v[7:0], v[7:0]} : v); reg_write(1, ad[15:0]); reg_write(2, {6'h00, 1'b0, byte_, ad[23:16]}); pi_doe = 0;
    txn_wait(1.0e6, ok); if (!ok) fail("write never finished");
  end endtask
  task c_read(input [23:0] ad, input byte_, input real limit, output [15:0] v); begin
    reg_write(1, ad[15:0]); reg_write(2, {6'h00, 1'b1, byte_, ad[23:16]}); pi_doe = 0;
    pi_a = 0; #(gpio_ns) pi_rd = 1;
    txn_wait(limit, ok); #(gpio_ns) v = pi_d; pi_rd = 0; #(gpio_ns);
    if (!ok) begin fail("read never finished"); v = 16'hFFFF; end
  end endtask

  // ---------------- the reference 68000's cycles (on C8MF, the Plus 68000's CLK) ----------------
  task r_cycle(input [23:0] ad, input rd, input byte_, input [15:0] wv, output [15:0] v); integer w; begin
    @(posedge c8mf);                                    // S0
    @(negedge c8mf);                                    // S1
    #35 r_oe = 1; r_a = ad[23:1];
    @(posedge c8mf);                                    // S2
    #(REF_TAS); r_as = 0;
    if (!rd) r_rw = 0;
    if (rd) begin r_uds = byte_ ? ad[0] : 1'b0; r_lds = byte_ ? !ad[0] : 1'b0; end
    @(negedge c8mf);                                    // S3
    if (!rd) begin #35 r_doe = 1; r_d = wv; end
    @(posedge c8mf);                                    // S4
    if (!rd) begin #(REF_TAS); r_uds = byte_ ? ad[0] : 1'b0; r_lds = byte_ ? !ad[0] : 1'b0; end
    w = 0;
    @(negedge c8mf);                                    // end of S4: /DTACK (20 ns setup)
    while (!(dtack_n === 1'b0) && w < 400000) begin @(negedge c8mf); w = w + 1; end
    @(negedge c8mf);                                    // entering S7: data latched (15 ns setup)
    v = d;
    if (rd && cur_kind >= 0) begin
      margin(cur_kind);
      case (cur_kind)
        0: if (m_ram < 15.0) fail("reference 68000: RAM data not valid 15 ns before S7");
        1: if (m_rom < 15.0) fail("reference 68000: ROM data not valid 15 ns before S7");
        3: if (m_scc < 15.0) fail("reference 68000: SCC data not valid 15 ns before S7");
        4: if (m_ncr < 15.0) fail("reference 68000: 5380 data not valid 15 ns before S7");
        5: if (m_iwm < 15.0) fail("reference 68000: IWM data not valid 15 ns before S7");
        default: ;
      endcase
    end
    #40 r_as = 1; r_uds = 1; r_lds = 1;
    @(posedge c8mf);                                    // S0 of the next
    #(REF_DOH) r_doe = 0; r_rw = 1;
  end endtask

  // ---------------- one access, either master ----------------
  task wr16(input [23:0] ad, input [15:0] v); reg [15:0] x; begin if (ad[23:20] == 4'hD) iwm_acc = iwm_acc + 1; if (MASTER) r_cycle(ad, 0, 0, v, x); else c_write(ad, v, 0); end endtask
  task wr8(input [23:0] ad, input [7:0] v); reg [15:0] x; begin if (ad[23:20] == 4'hD) iwm_acc = iwm_acc + 1; if (MASTER) r_cycle(ad, 0, 1, {v, v}, x); else c_write(ad, {v, v}, 1); end endtask
  task rd16(input [23:0] ad, output [15:0] v); begin if (ad[23:20] == 4'hD) iwm_acc = iwm_acc + 1; if (MASTER) r_cycle(ad, 1, 0, 0, v); else c_read(ad, 0, 1.0e6, v); end endtask
  task rd8(input [23:0] ad, output [7:0] v); reg [15:0] w; begin
    if (ad[23:20] == 4'hD) iwm_acc = iwm_acc + 1;
    if (MASTER) r_cycle(ad, 1, 1, 0, w); else c_read(ad, 1, 1.0e6, w);
    v = ad[0] ? w[7:0] : w[15:8];
  end endtask
  task expect16(input [8*48-1:0] what, input [15:0] got, input [15:0] want); begin
    checks = checks + 1;
    if (got !== want) begin errors = errors + 1; if (errors < 40) $display("FAIL %t: %0s: got %h, want %h", $time, what, got, want); end
  end endtask
  task expect1(input [8*64-1:0] what, input c); begin
    checks = checks + 1;
    if (c !== 1'b1) begin errors = errors + 1; $display("FAIL %t: %0s", $time, what); end
  end endtask
  task gap(input integer j); begin #(7.0 * j + 3.0); end endtask
  // the VIA: register r at $EFE1FE + r x $200 (vBufA = 15, vDirA = 3)
  function [23:0] VIA(input [3:0] r); VIA = 24'hEFE1FE + 24'h000200 * r; endfunction

`ifndef NO_IWM
  function [23:0] IWM(input [3:0] n); IWM = 24'hDFE1FF + 24'h000200 * n; endfunction
  reg [7:0] dec [0:63]; integer dec_n;
  task wr_decode; integer i, kk, q, nb; reg [7:0] cur; begin
    dec_n = 0; nb = 0; cur = 0;
    if (wr_tn > 0) begin
      cur = 8'h01; nb = 1;
      for (i = 1; i < wr_tn; i = i + 1) begin
        kk = (wr_t[i] - wr_t[i - 1]) / CELL;
        for (q = 1; q <= kk; q = q + 1) begin
          cur = {cur[6:0], (q == kk) ? 1'b1 : 1'b0}; nb = nb + 1;
          if (nb == 8) begin if (dec_n < 64) dec[dec_n] = cur; dec_n = dec_n + 1; nb = 0; cur = 0; end
        end
      end
      if (nb != 0) begin if (dec_n < 64) dec[dec_n] = cur << (8 - nb); dec_n = dec_n + 1; end
    end
  end endtask
  task iwm_tests(input integer fast); reg [7:0] b8, mode; reg [7:0] nib [0:63]; reg [7:0] wb [0:7];
    integer i, n, got, dev0, acc0, found, under, first_miss; real g0, p0; realtime tf, q7_low; begin
    g0 = gpio_ns; p0 = poll_ns;
    if (fast) begin gpio_ns = 2.0 * PI_HALF + 1.0; poll_ns = 1.0; end
    mode = 8'h1F;                                         // the Plus ROM's mode: FCLK = C8M
    dev0 = iwm_devs; acc0 = iwm_acc;
    cur_kind = -1;
    rd8(IWM(8), b8); rd8(IWM(13), b8); wr8(IWM(15), mode);
    cur_kind = 5; rd8(IWM(14), b8);
    expect16("IWM: the status register reads the mode back", {8'h00, b8 & 8'h1F}, {8'h00, mode & 8'h1F});
    expect16("IWM: status: SENSE high, motor off", {8'h00, b8 & 8'hE0}, 16'h0080);
    cur_kind = -1;
    for (i = 0; i < 4; i = i + 1) rd8(IWM(2 * i + 1), b8);
    expect1("IWM: PHASE0-3 set by their four accesses", iwm_ph === 4'hF);
    for (i = 0; i < 4; i = i + 1) rd8(IWM(2 * i), b8);
    expect1("IWM: PHASE0-3 cleared by their four accesses", iwm_ph === 4'h0);
    rd8(IWM(11), b8); rd8(IWM(9), b8);
    expect1("IWM: motor on, drive 2 enabled", iwm_en2_n === 1'b0 && iwm_en1_n === 1'b1);
    rd8(IWM(10), b8);
    expect1("IWM: drive 1 selected", iwm_en1_n === 1'b0 && iwm_en2_n === 1'b1);
    flux_bytes[0] = 8'hFF; flux_bytes[1] = 8'hFF; flux_bytes[2] = 8'hFF; flux_bytes[3] = 8'hD5; flux_bytes[4] = 8'hAA;
    flux_bytes[5] = 8'h96; flux_bytes[6] = 8'hDE; flux_bytes[7] = 8'hAA; flux_bytes[8] = 8'hEB; flux_n = 9;
    cur_kind = 5; rd8(IWM(12), b8);
    flux_go = 1; got = 0; n = 0;
    while (flux_go && n < 4000) begin
      rd8(IWM(12), b8); n = n + 1;
      if (b8[7]) begin if (got < 64) nib[got] = b8; got = got + 1; #2000; end
    end
    found = 0;
    for (i = 0; i + 4 < got && i + 4 < 64; i = i + 1)
      if (nib[i] == 8'hD5 && nib[i + 1] == 8'hAA && nib[i + 2] == 8'h96 && nib[i + 3] == 8'hDE && nib[i + 4] == 8'hAA) found = 1;
    $write("  IWM read%0s: %0d nibbles in %0d polls:", fast ? " (fast Pi)" : "", got, n);
    for (i = 0; i < got && i < 12; i = i + 1) $write(" %h", nib[i]); $write("\n");
    expect1("IWM read: D5 AA 96 DE AA came through the data register in order, none lost or doubled", found == 1);
    wb[0] = 8'hFF; wb[1] = 8'hD5; wb[2] = 8'hAA; wb[3] = 8'hAD; wb[4] = 8'h96; wb[5] = 8'hB7; wb[6] = 8'hDE; wb[7] = 8'hAA;
    if (fast) begin wb[3] = 8'hEB; wb[5] = 8'hF7; end
    cur_kind = -1; rd8(IWM(9), b8); rd8(IWM(13), b8);
    wr_tn = 0; wr_rec = 1; under = 0; first_miss = 0; q7_low = 0;
    fork
      begin @(negedge iwm_n); tf = $realtime; @(posedge iwm_n); q7_low = $realtime - tf; end
      wr8(IWM(15), wb[0]);
    join
    for (i = 1; i < 8; i = i + 1) begin
      n = 0; cur_kind = 5;
      rd8(IWM(12), b8);
      while (!b8[7] && n < 400) begin rd8(IWM(12), b8); n = n + 1; end
      if (!b8[6]) begin if (i == 1) first_miss = 1; else if (!first_miss) under = under + 1; end
      cur_kind = -1; wr8(IWM(13), wb[i]);
    end
    #(CELL * 24.0);
    rd8(IWM(14), b8); rd8(IWM(8), b8);
    wr_rec = 0; wr_decode;
    $write("  IWM write%0s: decoded from WRDATA:", fast ? " (fast Pi)" : "");
    for (i = 0; i < dec_n && i < 10; i = i + 1) $write(" %h", dec[i]); $write("\n");
    if (first_miss) begin
      iwm_first_miss = iwm_first_miss + 1;
      $display("  IWM write%0s: the first byte missed the IWM's first load (the Q7-high access held /DEV low %0.0f ns)", fast ? " (fast Pi)" : "", q7_low);
    end
    expect1("IWM write: no underrun after the first byte was loaded", under == 0);
    n = 0; for (i = 0; i < 8; i = i + 1) if (i < dec_n && dec[i] === wb[i]) n = n + 1;
    expect1("IWM write: the eight bytes written came out on WRDATA, in order", n == 8);
    expect1("IWM: exactly one /DEV pulse per IWM access (no glitch, none missed)", iwm_devs - dev0 == iwm_acc - acc0);
    gpio_ns = g0; poll_ns = p0; cur_kind = -1;
  end endtask
`endif

  // ---------------- the tests ----------------
  reg [15:0] v, st; reg [7:0] b; integer j, k, n0, n1, r0;
  initial begin
    for (j = 0; j < 2097152; j = j + 1) mem[j] = j[15:0] ^ 16'h5A5A;
    for (j = 0; j < 16; j = j + 1) via_r[j] = 8'h40 + j;
    for (j = 0; j < 4; j = j + 1) scc_r[j] = 8'h20 + j;
    for (j = 0; j < 8; j = j + 1) ncr_r[j] = 8'h60 + j;
    #2000 por = 0;
    // let the video counters settle (a frame and a bit), then start 2 ms into a frame: the tests (about 2 ms)
    // then run in the visible part of the screen, where video takes every other RAM cycle, and in the blanking
    // of every line, where the CPU has them all
    @(negedge vs_n); @(negedge vs_n); #2000000;
    if (MASTER != 0) begin status_write(2); #5000; end
    if (MASTER == 0) begin
      status_write(1); #1500; status_write(0); #100;
      status_write(0); #20000; status_write(2); #5000;
      status_read(st);
      expect1("card identity (bit 12) and bus granted (bit 11)", st[12] === 1'b1 && st[11] === 1'b1);
    end
    // the overlay: on after reset (the VIA's PA4 an input, pulled up): ROM at 0 and at $400000, RAM at $600000
    expect1("overlay on after reset", overlay === 1'b1);
    chk = 1;
    cur_kind = 1; rd16(24'h000100, v); expect16("ROM at $000100 with the overlay on", v, {8'h80, ~8'h80});
    rd16(24'h400100, v); expect16("ROM word", v, {8'h80, ~8'h80});
    cur_kind = -1; wr16(24'h600200, 16'h1234); cur_kind = 0; rd16(24'h600200, v); expect16("RAM at $600000 with the overlay on", v, 16'h1234);
    // the ROM's way out: PA4 low (vBufA, then vDirA)
    cur_kind = -1;
    if (MASTER == 0) begin wr8(VIA(15), 8'h48); wr8(VIA(3), 8'h7F); end
    else begin ora = 8'h48; ddra = 8'h7F; #1; end               // (the reference 68000 does no 6800 cycles)
    expect1("overlay off after the VIA write", overlay === 1'b0);
    cur_kind = 0; rd16(24'h200200, v); expect16("the overlay's $600200 is RAM's $200200", v, 16'h1234);

`ifdef IWM_SWEEP
    $display("PASS"); $finish;
`endif
    // 1. RAM: words and bytes, the cycle's start swept across the RAM cycle's phases, video and CPU slots;
    //    both banks
    cur_kind = -1;
    for (j = 0; j < 96; j = j + 1) begin gap(j); wr16(24'h010000 + 2 * j, 16'h1111 * (j % 15) ^ j); end
    cur_kind = 0;
    for (j = 0; j < 96; j = j + 1) begin gap(j + 5); rd16(24'h010000 + 2 * j, v); expect16("RAM word", v, 16'h1111 * (j % 15) ^ j); end
    cur_kind = -1;
    for (j = 0; j < 32; j = j + 1) begin gap(j); wr8(24'h011000 + j, 8'h80 + j); end
    cur_kind = 0;
    for (j = 0; j < 16; j = j + 1) begin gap(j + 3); rd16(24'h011000 + 2 * j, v); expect16("RAM bytes as a word", v, 16'h8081 + 16'h0202 * j); end
    for (j = 0; j < 16; j = j + 1) begin gap(j); rd8(24'h011001 + 2 * j, b); expect16("RAM odd byte", {8'h00, b}, 8'h81 + 2 * j); end
    cur_kind = -1;
    for (j = 0; j < 24; j = j + 1) begin gap(j); wr16(24'h000000 + 24'h0A5A5A * j & 24'h3FFFFE, 16'hC000 + j); end
    cur_kind = 0;
    for (j = 0; j < 24; j = j + 1) begin gap(j + 2); rd16(24'h000000 + 24'h0A5A5A * j & 24'h3FFFFE, v); expect16("RAM, addresses across both banks", v, 16'hC000 + j); end
    // the screen: what the card writes is what the video fetches (the last line of the main screen)
    cur_kind = -1;
    for (j = 0; j < 32; j = j + 1) wr16(24'h3FFC80 - 64 + 2 * j, 16'hF0F0 ^ j);
    cur_kind = 1;
    for (j = 0; j < 32; j = j + 1) begin gap(j); rd16(24'h400000 + 2 * j, v); expect16("ROM", v, {j[7:0], ~j[7:0]}); end

    // 2. The VIA at every E phase
    cur_kind = 2;
    if (MASTER == 0)
      for (j = 0; j < 30; j = j + 1) begin
        #(127.66 * (j % 10) + 9.0 * (j / 10));
        e_hist[ecnt] = e_hist[ecnt] + 1;
        if (j % 3 == 2) begin cur_kind = -1; wr8(VIA(7), 8'hA0 + j); cur_kind = 2; rd8(VIA(7), b); expect16("VIA write then read", {8'h00, b}, 8'hA0 + j); end
        else begin rd8(VIA(8 + j % 7), b); expect16("VIA read", {8'h00, b}, 8'h48 + (j % 7)); end
      end

    // 3. The SCC: byte reads at $9FFFF8/A, writes at $BFFFF9/B; a word read resets it
    cur_kind = -1;
    r0 = scc_resets;
    wr8(24'hBFFFF9, 8'h5C); wr8(24'hBFFFFB, 8'hC5);
    cur_kind = 3;
    for (j = 0; j < 12; j = j + 1) begin gap(j); rd8(24'h9FFFF8 + 2 * (j & 1), b); expect16("SCC read", {8'h00, b}, (j & 1) ? 8'hC5 : 8'h5C); end
    expect1("SCC: byte reads and writes never reset it", scc_resets == r0);
    cur_kind = -1;
    rd16(24'h9FFFF8, v);
    expect1("SCC: a word read in $9xxxxx resets it (/LDS is its /WR)", scc_resets == r0 + 1);

    // 4. Onboard Z53C8003VSG (U9): both $580000 (A17=0, tests 512Ke ROM-safe isolation!) and Aurora68's $5FF000/$5FF260/$5FF201
    cur_kind = -1; n0 = ncr_wr;
    expect1("53C80: reset was pulsed during power-on reset", sc_rst_cnt >= 1 && sc_rst_n === 1'b1);
    for (j = 0; j < 4; j = j + 1) begin gap(j); wr8(24'h580001 + 16 * j, 8'h30 + j); end
    for (j = 4; j < 8; j = j + 1) begin gap(j); wr8(24'h5FF001 + 16 * j, 8'h60 + j); end
    expect1("53C80: one /IOW per register write", ncr_wr == n0 + 8);
    cur_kind = 4;
    for (j = 0; j < 4; j = j + 1) begin gap(j); rd8(24'h580000 + 16 * j, b); expect16("53C80 register read ($580000+)", {8'h00, b}, 8'h30 + j); end
    for (j = 4; j < 8; j = j + 1) begin gap(j); rd8(24'h5FF000 + 16 * j, b); expect16("53C80 register read ($5FF000+)", {8'h00, b}, 8'h60 + j); end
    n0 = dma_rd;
    for (j = 0; j < 3; j = j + 1) begin gap(j); rd8(24'h580200, b); expect16("pseudo-DMA read ($580200)", {8'h00, b}, dma_out - 8'h11); end
    for (j = 0; j < 3; j = j + 1) begin gap(j); rd8(24'h5FF260, b); expect16("pseudo-DMA read ($5FF260)", {8'h00, b}, dma_out - 8'h11); end
    expect1("pseudo-DMA: one /DACK read per access", dma_rd == n0 + 6);
    cur_kind = -1; n1 = dma_wr;
    for (j = 0; j < 2; j = j + 1) begin gap(j); wr8(24'h580201, 8'h70 + j); expect16("pseudo-DMA write ($580201)", {8'h00, dma_in_last}, 8'h70 + j); end
    for (j = 2; j < 4; j = j + 1) begin gap(j); wr8(24'h5FF201, 8'h70 + j); expect16("pseudo-DMA write ($5FF201)", {8'h00, dma_in_last}, 8'h70 + j); end
    expect1("pseudo-DMA: one /IOW per write", dma_wr == n1 + 4);
    // Test M68K_SCSI_DRQ readback in REG_STATUS[2]
    sc_drq = 1'b1; #50; status_read(st); expect1("53C80 DRQ high visible in REG_STATUS[2]", st[2] === 1'b1);
    sc_drq = 1'b0; #50; status_read(st); expect1("53C80 DRQ low visible in REG_STATUS[2]", st[2] === 1'b0);

    if (MASTER == 0) begin
      // 5. No /BERR on the Plus: a read in every megabyte ends (with /DTACK or /VPA)
      cur_kind = -1; r0 = errors;
      for (j = 0; j < 16; j = j + 1) c_read({j[3:0], 20'h00100} | (j == 5 ? 24'h0FF000 : 0), 0, 2.0e5, v);
      expect1("no /BERR on the Plus: a read in each megabyte ends", errors == r0);

      // 6. A fast Pi: the next transaction begun as soon as PI_TXN_IN_PROGRESS drops
      $display("  hold with the testbench's usual Pi (%0.0f ns a GPIO access): address %0.1f ns, write data %0.1f ns", gpio_ns, hold_a_min, hold_d_min);
      hold_a_min = 1.0e9; hold_d_min = 1.0e9;
      gpio_ns = 2.0 * PI_HALF + 1.0; poll_ns = 1.0;
      for (j = 0; j < 40; j = j + 1) wr16(24'h012000 + 2 * j, 16'hF00F ^ (j * 16'h0101));
      cur_kind = 0;
      for (j = 0; j < 40; j = j + 1) begin rd16(24'h012000 + 2 * j, v); expect16("RAM, fast Pi", v, 16'hF00F ^ (j * 16'h0101)); end
      cur_kind = -1;
      for (j = 0; j < 8; j = j + 1) begin wr8(24'hBFFFF9 + 2 * (j & 1), 8'h10 + j); end
      cur_kind = 3; rd8(24'h9FFFF8, b); expect16("SCC, fast Pi", {8'h00, b}, 8'h16); rd8(24'h9FFFFA, b); expect16("SCC, fast Pi", {8'h00, b}, 8'h17);
      // Fast-Pi back-to-back 53C80 + motherboard cycles (interleaved!)
      cur_kind = -1;
      for (j = 0; j < 8; j = j + 1) begin
        wr8(24'h5FF001 + 16 * j, 8'hA0 + j);
        wr16(24'h012100 + 2 * j, 16'hC000 + j);
      end
      for (j = 0; j < 8; j = j + 1) begin
        cur_kind = 4; rd8(24'h5FF000 + 16 * j, b); expect16("53C80 interleaved, fast Pi", {8'h00, b}, 8'hA0 + j);
        cur_kind = 0; rd16(24'h012100 + 2 * j, v); expect16("RAM interleaved, fast Pi", v, 16'hC000 + j);
      end
      gpio_ns = 20.0; poll_ns = 20.0;

`ifndef NO_IWM
      // 7a. The IWM, at the usual Pi and at the fast one
      iwm_tests(0); iwm_tests(1);
`endif
      // 7. The Plus's own reset (the programmer's switch): the VIA resets, so the overlay is back; a RAM write
      //    to $023000 then goes to the ROM's space (A17 high: the ROM is not enabled) and is lost
      por = 1; #30000; por = 0; #40000;
      status_read(st); expect1("after the Plus's reset: the card has the bus again", st[11] === 1'b1);
      expect1("after the Plus's reset: the overlay is on again", overlay === 1'b1);
      wr16(24'h023000, 16'h7777);
      wr8(VIA(15), 8'h48); wr8(VIA(3), 8'h7F);
      cur_kind = 0; rd16(24'h023000, v);
      expect1("a RAM write made while the overlay was on did not reach RAM", v !== 16'h7777);
      wr16(24'h023000, 16'h7777); rd16(24'h023000, v); expect16("RAM after the overlay is off again", v, 16'h7777);

      // 8. Stock mode (Interrupt switch held through RESET): release RESET first, then release Interrupt.
      //    The CPLD must let go of /BR and three-state all bus outputs so the Plus's own 68000 boots from ROM.
      //    A normal RESET (without Interrupt) brings the card back; releasing Interrupt before RESET cancels.
      ipl2_sw = 1; #1000;
      por = 1; #20000;                                    // > 4 C8M clocks with /RESET and /IPL2 both low
      expect1("stock mode (in reset): /BR released after 4 C8M clocks", br_n === 1'b1);
      por = 0; #5000;                                     // release RESET while Interrupt is still held
      ipl2_sw = 0; #5000;                                 // then release Interrupt
      expect1("stock mode: /BR stays high (68000 owns the bus)", br_n === 1'b1);
`ifdef BGACK_5V
      expect1("stock mode: /BG is high (68000 reclaimed the bus)", bg_n === 1'b1);
`endif
      expect1("stock mode: /RESET is high (not held by card)", reset_n === 1'b1);
      expect1("stock mode: card bus outputs and latches three-stated",
              dut.bus_enable === 1'b0 && as_card === 1'b1 && la_oe_n === 1'b1 && ldw_oe_n === 1'b1 && uds_n === 1'b1 && lds_n === 1'b1 && rw === 1'b1 && vma_n === 1'b1 && fc === 3'bzzz);
      expect1("stock mode: all eight 53C80 CPLD pins three-stated and pulled high by R30-R34",
              dut.sc_tri === 1'b1 && sc_a0 === 1'bz && sc_a1 === 1'bz && sc_a2 === 1'bz &&
              sc_cs_n === 1'b1 && sc_dack_n === 1'b1 && sc_ior_n === 1'b1 && sc_iow_n === 1'b1 && sc_rst_n === 1'b1);
      status_read(st);
      expect1("stock mode: REG_STATUS reports stock_mode=1, own_ok=0, sw_stock=1",
              st[10] === 1'b1 && st[11] === 1'b0 && st[1] === 1'b1);
      expect1("stock mode: overlay is on so 68000 sees ROM at $000000", overlay === 1'b1);
      // Verify the Plus's own 68000 can boot-read its ROM vectors ($000000..$000006) and $400000 with zero contention
      cur_kind = -1;
      for (j = 0; j < 4; j = j + 1) begin
        r_cycle(24'h000000 + 2 * j, 1, 0, 16'h0000, v);
        expect16("stock mode: 68000 ROM boot vector read ($000000+)", v, {j[7:0], ~j[7:0]});
      end
      for (j = 0; j < 4; j = j + 1) begin
        r_cycle(24'h400000 + 2 * j, 1, 0, 16'h0000, v);
        expect16("stock mode: 68000 ROM read ($400000+)", v, {j[7:0], ~j[7:0]});
      end
      r_oe = 0; #2000;                                    // 68000 yields bus on next reset

      // 8b. Normal RESET returns control to the card
      por = 1; #20000; por = 0; #40000;
      status_read(st);
      expect1("after normal reset from stock mode: card reclaims bus (own_ok=1, stock_mode=0)",
              st[11] === 1'b1 && st[10] === 1'b0 && st[1] === 1'b0 && br_n === 1'b0);
      wr8(VIA(15), 8'h48); wr8(VIA(3), 8'h7F);            // clear overlay again
      wr16(24'h023000, 16'h5A5A); cur_kind = 0; rd16(24'h023000, v);
      expect16("RAM access after returning from stock mode", v, 16'h5A5A);

      // 8c. Releasing Interrupt BEFORE releasing RESET cancels stock mode
      ipl2_sw = 1; #1000;
      por = 1; #20000;
      ipl2_sw = 0; #5000;                                 // Interrupt let go while /RESET still low
      por = 0; #40000;
      status_read(st);
      expect1("stock mode cancel (Interrupt released before RESET): card stays active",
              st[11] === 1'b1 && st[10] === 1'b0 && st[1] === 1'b0 && br_n === 1'b0);
    end

`ifndef NO_IWM
    if (MASTER != 0) iwm_tests(0);
`endif
    // ---------------- the report ----------------
    $display("MASTER %0d  LAG %0.1f ns  PI_CLK %0.0f MHz  TCO %0.1f ns  C8M_STAGES %0d  HOLD_TICKS %0d  PAL %0.0f/%0.0f ns  245 T/R on %0s",
             MASTER, LAG, 500.0 / PI_HALF, TCO, C8M_STAGES, HOLD_TICKS, TPD_PAL, TCO_PAL, DIR_FROM_RW ? "R/~W" : "RAM_R/~W");
    $display("  /AS fell %0.1f..%0.1f ns after the board's C8M rose (S2 is 63.8 ns); in S3: %0d; with /DTACK still low from the last cycle: %0d",
             as_off_min, as_off_max, as_in_s3, stale_dtack);
    $write("  RAM-cycle phase at /AS, CPU slots:"); for (j = 0; j < 8; j = j + 1) $write(" %0d", ph_hist[j]);
    $write("; video slots:"); for (j = 8; j < 16; j = j + 1) $write(" %0d", ph_hist[j]); $write("\n");
    if (MASTER == 0) begin $write("  E phase at VIA cycle start:"); for (j = 0; j < 10; j = j + 1) $write(" %0d", e_hist[j]); $write("\n"); end
    $display("  RAS low min %0.1f ns, precharge min %0.1f ns, runts %0d; RA set up %0.1f ns before RAS, %0.1f before CAS",
             min_ras_low, min_ras_high, runts, ra_su_ras, ra_su_cas);
    $display("  RAM accesses: CPU %0d, video and sound %0d; RA moved within tRAH of a RAS with no access %0d; write data set up %0.1f ns on RDQ",
             ram_acc_cpu, ram_acc_vid, rah_bad_idle, wr_su_min);
    if (MASTER == 0) $display("  /DTACK taken a C8M clock before a 68000 would: %0d times", dtack_early);
`ifdef BGACK_5V
    $display("  /BGACK tied to +5 V; the card took the bus %0d times, on /BR and /BG alone", takes);
    checks = checks + 1; if (MASTER == 0 && takes < 2) fail("the card did not take the bus at power-up and again after the reset");
`endif
    if (MASTER == 0) $display("  bus cycles %0d; S0 let a C8M rising edge pass while holding (a C8M clock lost): %0d (VIA cycles: %0d)", card_cycles, s0_extra, s0_extra_vpa);
    $display("  video shift-register loads %0d (bad %0d), sound loads %0d", vid_loads, vid_bad, snd_loads);
    $display("  address held %0.1f ns after /AS rose, %0.1f ns after the strobes rose (until it changed or was let go)", hold_arel_min, hold_arel_ds_min);
    $display("  hold after /AS rose: address %0.1f ns; after the strobes rose: write data %0.1f ns%0s; write data driven %0.1f ns after the strobes rose",
             hold_a_min, hold_d_min, MASTER ? "" : " (fast Pi)", hold_drv_min);
    $display("  read data valid before the latch closed: RAM %0.1f, ROM %0.1f, VIA %0.1f, SCC %0.1f, 5380 %0.1f, IWM %0.1f ns",
             m_ram, m_rom, m_via, m_scc, m_ncr, m_iwm);
`ifndef NO_IWM
    $display("  IWM (FCLK C8M, mode $1F): /DEV pulses %0d, accesses %0d; A0-A3 set up %0.1f ns before /DEV fell; write data set up %0.1f ns before /DEV rose,",
             iwm_devs, iwm_acc, iwm_asu_min, iwm_dsu_min);
    $display("       driven %0.1f ns and unchanged %0.1f ns after it (the IWM wants 10); %0d writes taken; first bytes that missed the first load: %0d",
             iwm_hold_drv, iwm_hold_val, iwm_wcaps, iwm_first_miss);
`endif
    $display("  VIA select setup %0.1f ns (>= 180), write data setup %0.1f ns (>= 300); VIA cycles %0d",
             via_min_setup, via_min_wsetup, via_cycles);
    $display("  SCC: address setup %0.1f ns, write data set up %0.1f ns before /WR fell and %0.1f before it rose, recovery %0.1f ns, accesses %0d, resets %0d",
             scc_min_asu, scc_min_dsu_f, scc_min_dsu, scc_min_rec, scc_acc, scc_resets);
    $display("  53C80 (onboard U9): reg wr %0d, rd %0d, DMA wr %0d, rd %0d; setup %0.1f ns, pulse %0.1f ns, addr/CS hold %0.1f ns, wr data hold %0.1f ns",
             ncr_wr, ncr_rd, dma_wr, dma_rd, sc_su_min, sc_pw_min, sc_ah_min, ncr_hold_min);
    if (MASTER == 0) begin
      checks = checks + 1;
      k = 0; for (j = 0; j < 16; j = j + 1) if (ph_hist[j] != 0) k = k + 1;
      if (k < 8) fail("coverage: /AS fell in fewer than eight RAM-cycle phases and slots");
      k = 0; for (j = 0; j < 10; j = j + 1) if (e_hist[j] != 0) k = k + 1;
      checks = checks + 1; if (k < 10) fail("coverage: VIA cycles began in fewer than ten E phases");
      checks = checks + 1; if (m_ram < 2.0 || m_rom < 2.0 || m_via < 2.0 || m_scc < 2.0 || m_ncr < 2.0 || m_iwm < 2.0) fail("a read latch closed before its data was valid");
      checks = checks + 1; if (hold_arel_ds_min < HOLD_NS || hold_d_min < HOLD_NS) fail("address or write data changed too soon after the cycle ended");
    end
    $display("%0d checks, %0d failures", checks, errors);
    if (errors == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end
  initial begin #100000000 $display("FAIL: simulation time limit"); $finish; end
endmodule
