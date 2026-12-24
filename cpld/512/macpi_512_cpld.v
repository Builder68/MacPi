// SPDX-License-Identifier: MIT
/*
 * macpi_512_cpld.v - the MacPi 512 board's CPLD firmware (ID 00105501), for a Macintosh 128K, 512K or 512Ke (and Plus
 * with mac.sescsi=empty on the motherboard), the board on a clip over the 68000, which stays in place (22 December 2026).
 *
 * Forked from macpi_plus_cpld.v (/BR-only arbitration: /BGACK is tied to +5 V on the 128K/512K/512Ke/Plus) and adds a
 * fourth state machine (sc_state) driving the MacPi 512's onboard Z53C8003VSG SCSI controller (U9) on Bank-2 pins
 * (PIN_70 M68K_SCSI_DRQ via U6, PIN_84..87 /CS, /DACK, /IOR, /IOW, PIN_89/91/92 A0..A2, PIN_95 /RESET) while sharing
 * PLUS_D[15:8] behind U2/U3 (74LVC16373):
 *  - Local $580000-$5FFFFF intercept (A23..A19 = 01011): on a 128K/512K/512Ke there is no CAS PAL, so BMU1 asserts /ROM
 *    across $400000-$5FFFFF ignoring A20 and /AS. During any $580000-$5FFFFF access the 68000 cycle machine stays idle
 *    (LTCH_A_OE_n = 1 so 2.2k pull-ups R35-R37 park PLUS_A[23:21] at 3'b111 where BMU1 keeps /ROM = 1 and /RAM = 1;
 *    /AS, /UDS, /LDS and R/W stay high) while sc_state runs a local 200 MHz-timed 53C80 cycle (20 ns setup, 180 ns
 *    read-latch / 185 ns strobe, 5 ns pre-rise latch close, 40 ns post-rise hold).
 *  - Stock mode (Interrupt held through /RESET): all eight SCSI_* outputs three-state immediately (even with no Pi
 *    clock) so external 10k pull-ups R30-R34 hold U9 deselected and High-Z on PLUS_D[15:8].
 *
 * macpi_se_cpld.v - the MacPi SE card's CPLD firmware, derived from the CPLD of Aurora68's Card P, a card for the Macintosh SE's 96-pin processor
 * direct slot carrying a Raspberry Pi 3A+ (or a Zero 2 W) on its 40-pin header.
 *
 * Copyright 2020 Claude Schwarz
 * Copyright 2020 Niklas Ekstrom - rewrite in Verilog
 * Copyright 2026 Aurora68 project - the slot card's additions
 *
 * This is the MacPi_SE board's copy, cut down on 18 December 2026 to what that board uses in a Macintosh SE: the
 * fan PWM and tachometer, the stock mode asked for by the kernel, the slot power input and the activity LED's
 * stretcher are gone (CHANGELOG.md), to fit an EPM240. The bus cycles, the arbitration and the Interrupt-switch stock mode are unchanged.
 *
 * Derived from the classic PiStorm's rtl/pistorm.v (github.com/captain-amygdala/pistorm, MIT licence, notice
 * below), and wired like the PiStorm Rev B board: the CPLD's pins reach the bus through two SN74CBTD3384
 * bus switches (the 68000's strobes, function codes, /DTACK, /VPA, /BERR, E, /VMA, interrupts, /RESET and the
 * arbitration lines) and four 74LVC16373 latches (address and data), with the 68000 clock (here the slot's
 * C8M) on a 22 ohm resistor. The pin numbers of every signal the PiStorm has are the PiStorm's
 * (macpi_512_cpld.qsf). What is kept word for word is the Pi-side protocol: four registers selected by
 * PI_A[1:0] (REG_DATA, REG_ADDR_LO, REG_ADDR_HI, REG_STATUS), the read and write strobes on GPIO 6 and 7,
 * PI_TXN_IN_PROGRESS on GPIO 0, PI_IPL_ZERO on GPIO 1, PI_RESET on GPIO 5, the 200 MHz clock from the
 * Pi's GPCLK0 on GPIO 4, the latch strobes; so the kernel's transport (emu68/src/psmac/psmac_gpio.c)
 * runs unchanged. What is new (docs/22 sections 2 to 4 and docs/18 section 8, C2):
 *
 *  - Bus arbitration, as the MicroMac Performer did it from this slot (docs/22 section 10): /BR is asserted
 *    from power-up (an open-drain output enabled by a register's power-up value, so no clock is needed) and
 *    stays asserted for as long as the card owns the bus, through every reset too; a 68000 stays off the bus
 *    while BR is asserted (MC68000 manual, 5.2.1 and Figure 5-18 (a)). As insurance the Performer did not
 *    take, the card also waits for /BG and an idle bus after every reset and then asserts /BGACK, which it
 *    holds with /BR. On the SE /RESET and /HALT are one net, so every reset of the board (the kernel's or the
 *    SE's) resets the 68000 too: the card lets go of /BGACK for the reset, keeps /BR, and after it takes the
 *    bus again exactly as at power-up. A 68000 that ran a cycle first would only delay the grant: the card
 *    drives nothing before /BG (docs/22 section 4, open question 1).
 *  - 6800 cycles against the board's E. The 68000 keeps generating E with the bus granted away (Apple,
 *    Designing Cards and Drivers, 3rd ed., ch. 13), so E is an input here (on the PiStorm's E pin): /VMA is
 *    asserted while E is low with two or more C8M clocks before E rises, the read latch is open while E is
 *    high and closes on the last C8M rising edge before E falls (447 ns after E rose, after the VIA's data is
 *    valid and before E's fall, so the VIA's 10 ns data hold is never in question), and the cycle ends after
 *    E falls.
 *  - RAM-safe /AS. /AS falls only on a C8M rising edge (the start of S2, C8M high), never in S3 or S4, as the
 *    BBU requires (ch. 13, Figures 13-2 and 13-3). The C8M edges are found by sampling C8M at 200 MHz, as the
 *    PiStorm samples its 68000 clock: the same S-state grid the Performer gets by running from C16M with C8M
 *    as a phase input, without a second clock domain. /PMCYC is not needed and not connected.
 *  - Read data sampled where a 68000 samples it. /DTACK, /BERR and /VPA are looked at on C8M falling edges only
 *    (the end of S4 and of each wait state); after /DTACK the read latch stays transparent for one more C8M
 *    clock and closes on the falling edge entering S7, and PI_TXN_IN_PROGRESS drops only after it closed.
 *    The classic machine closed the latch one clock earlier (docs/18 section 4). This needs transparent
 *    latches (74LVC16373), not edge-triggered ones: see README "Departures from the PiStorm".
 *  - /BERR ends a cycle and is reported. The card has no time-out of its own: the SE's gate array asserts
 *    /BERR whenever /AS stays low for about 250 ms (Apple, Table 13-2), and the kernel gives up at 300 ms.
 *  - Stock mode: the card lets go of /BR and /BGACK and three-states everything, so the SE starts its own ROM
 *    on its own 68000. Entered as on the Performer, with no switch on the card: hold the programmer's
 *    Interrupt switch (/IPL2) through a reset (four C8M clocks of it); the card then lets go of /BR and of its
 *    own hold on /RESET at once, and if Interrupt is still held when the reset ends it stays off until the
 *    next reset. Letting go of Interrupt first cancels. This part runs on C8M, not on the Pi's clock, so it
 *    works with no Pi at all.
 *  - An activity LED, on while the card holds /AS low.
 *  - Status bits for the kernel in REG_STATUS bits 0-12, which the classic CPLD returns as zero
 *    (Card P's PROTOCOL.md; here bits 7-2, the tachometer, are always 0 and bit 0, slot power, always 1).
 *    REG_STATUS writes with bit 15 set, Card P's settings, are ignored.
 *
 * Kept small for an EPM240 (240 logic elements).
 * Simulated with Icarus Verilog against a behavioural SE (tb/tb_card.v). Not run on hardware.
 *
 * ---- PiStorm licence (MIT) ----
 * Copyright (c) 2021 PiStorm developers
 * Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
 * associated documentation files (the "Software"), to deal in the Software without restriction, including
 * without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the
 * following conditions: The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
 * KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
 * PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR
 * ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
 */
`timescale 1ns/100ps
module macpi_512_cpld #(
    parameter C8M_STAGES = 3,           // 3: C8M's edges seen after two flip-flops, as on the PiStorm; 2: one
                                        // stage less, for a PI_CLK of 100 MHz or below (tb/tb_card_bbu.v)
    parameter HOLD_TICKS = 10           // PI_CLK ticks the address and write data stay driven after the strobes
                                        // rise: 10 = 50 ns at 200 MHz; at 100 MHz use 4 (40 ns: covers the Plus's
                                        // 25 ns A-grade PALs; 5 costs a C8M clock on most cycles). A 68000 guarantees 30 ns;
                                        // on a Mac Plus the IWM's /DEV and the SCC's /CE come from PALs that
                                        // decode /AS, so they let go up to 30 ns after it, and both chips need
                                        // address and data held past that (14 December 2026, Plus testbench)
  ) (
    // ---- the Pi (GPIO numbers as in emu68/src/pistorm/ps_protocol.h) ----
    output reg      PI_TXN_IN_PROGRESS, // GPIO0
    output reg      PI_IPL_ZERO,        // GPIO1
    input   [1:0]   PI_A,               // GPIO3..2
    input           PI_CLK,             // GPIO4, GPCLK0, 200 MHz
    output reg      PI_RESET,           // GPIO5: low while the board's /RESET is low (and not pulled by us)
    input           PI_RD,              // GPIO6
    input           PI_WR,              // GPIO7
    inout   [15:0]  PI_D,               // GPIO23..8

    // ---- the four 74LVC16373 latches (as on the PiStorm) ----
    output reg      LTCH_A_0,           // address latch 1, low half: A0-A7 (A0 not wired)
    output reg      LTCH_A_8,           // address latch 1, high half: A8-A15
    output reg      LTCH_A_16,          // address latch 2, low half: A16-A23
    output reg      LTCH_A_24,          // address latch 2, high half: not wired on the SE (24-bit bus)
    output          LTCH_A_OE_n,
    output reg      LTCH_D_RD_U,
    output reg      LTCH_D_RD_L,
    output reg      LTCH_D_RD_OE_n,
    output reg      LTCH_D_WR_U,
    output reg      LTCH_D_WR_L,
    output          LTCH_D_WR_OE_n,

    // ---- the slot, through the CBTD3384 bus switches (C8M through 22 ohm) ----
    input           M68K_CLK,           // the slot's C8M
    output  [2:0]   M68K_FC,
    inout           M68K_AS_n,          // driven while the card holds the bus, read while it does not
    output          M68K_UDS_n,
    output          M68K_LDS_n,
    output          M68K_RW,
    input           M68K_DTACK_n,
    input           M68K_BERR_n,
    input           M68K_VPA_n,
    input           M68K_E,             // the 68000's E: an input on the slot card
    output          M68K_VMA_n,
    input   [2:0]   M68K_IPL_n,
    inout           M68K_RESET_n,       // open drain; read back (on the SE it is also /HALT)
    inout           M68K_BR_n,          // open drain
    input           M68K_BG_n,

    // ---- onboard Z53C8003VSG SCSI controller (MacPi 512 Bank 2) ----
    input           M68K_SCSI_DRQ,      // PIN_70, through U6 (1A4 -> 1B4), active high
    output          SCSI_CS_n,          // PIN_84, R30 10k pull-up to +3V3
    output          SCSI_DACK_n,        // PIN_85, R31 10k pull-up to +3V3
    output          SCSI_IOR_n,         // PIN_86, R32 10k pull-up to +3V3
    output          SCSI_IOW_n,         // PIN_87, R33 10k pull-up to +3V3
    output          SCSI_A0,            // PIN_89, 68000 A4
    output          SCSI_A1,            // PIN_91, 68000 A5
    output          SCSI_A2,            // PIN_92, 68000 A6
    output          SCSI_RESET_n,       // PIN_95, R34 10k pull-up to +3V3 (active low on Z53C8003VSG pin 7)

    // ---- the rest of the card ----
    output          LED_ACT             // high: LED on, through R10
  );

  localparam REG_DATA    = 2'd0;
  localparam REG_ADDR_LO = 2'd1;
  localparam REG_ADDR_HI = 2'd2;
  localparam REG_STATUS  = 2'd3;

  wire c200m = PI_CLK;

  // ------------------------------------------------------------------------------------------
  // Synchronisers: every slot input is asynchronous to the Pi's 200 MHz clock. C8M gets three stages
  // as on the classic PiStorm (its edges time the cycle); the others two.
  // ------------------------------------------------------------------------------------------
  reg [2:0] c8m_sync = 3'b000;
  reg       e_sync = 1'b0;                  // its second stage is the edge registers, below
  reg [1:0] dtack_sync = 2'b11, vpa_sync = 2'b11;
  reg       berr_sync = 1'b1;               // its second stage is term_s and berr_only, below
  reg [1:0] bg_sync = 2'b11, as_sync = 2'b11, reset_sync = 2'b00;
  reg [1:0] swst_sync = 2'b00, drq_sync = 2'b00;
  reg       sw_hold = 1'b0, sw_stock = 1'b0;    // the Interrupt-switch stock mode, in C8M's domain (below)
  always @(posedge c200m) begin
    c8m_sync   <= {c8m_sync[1:0], M68K_CLK};
    e_sync     <= M68K_E;
    dtack_sync <= {dtack_sync[0], M68K_DTACK_n};
    vpa_sync   <= {vpa_sync[0], M68K_VPA_n};
    berr_sync  <= M68K_BERR_n;
    bg_sync    <= {bg_sync[0], M68K_BG_n};
    as_sync    <= {as_sync[0], M68K_AS_n};
    reset_sync <= {reset_sync[0], M68K_RESET_n};
    swst_sync  <= {swst_sync[0], sw_stock};
    drq_sync   <= {drq_sync[0], M68K_SCSI_DRQ};
  end
  wire sc_drq_s = drq_sync[1];
  // At 200 MHz /AS falls 25-50 ns after the gate array's C8M edge (C8M at the slot 10-30 ns late, then the
  // synchroniser); a 68000 may take 60 ns of that 63.8 ns state. At 100 MHz with C8M 30 ns late the third
  // stage puts /AS into S3 at the gate array: C8M_STAGES = 2 takes it out again (tb/tb_card_bbu.v).
  // Each edge is a register of its own, set from the synchroniser's first stage and the level the edges themselves have
  // made so far, so that it comes on the same tick as a comparison of the second and third stages would, with no logic
  // left to do in that tick (18 December 2026, for 200 MHz). The level is taken from the edges, not from the second
  // stage: a first stage still undecided may look high to one register and low to the next, and an edge that is missed
  // on one tick must then be seen on the next one, never lost.
  reg c8m_rise_r = 1'b0, c8m_fall_r = 1'b0, c8m_lev = 1'b0;
  reg e_rising = 1'b0, e_falling = 1'b0, e_lev = 1'b0;
  wire c8m_is = c8m_rise_r || (c8m_lev && !c8m_fall_r);
  wire e_s    = e_rising || (e_lev && !e_falling);
  always @(posedge c200m) begin
    c8m_lev    <= c8m_is;
    c8m_rise_r <= !c8m_is &&  c8m_sync[0];
    c8m_fall_r <=  c8m_is && !c8m_sync[0];
    e_lev      <= e_s;
    e_rising   <= !e_s &&  e_sync;
    e_falling  <=  e_s && !e_sync;
  end
  wire c8m_rising  = (C8M_STAGES == 2) ? !c8m_sync[1] &&  c8m_sync[0] : c8m_rise_r;
  wire c8m_falling = (C8M_STAGES == 2) ?  c8m_sync[1] && !c8m_sync[0] : c8m_fall_r;
  wire dtack_s = !dtack_sync[1];          // active high from here on
  wire vpa_s   = !vpa_sync[1];
  // what ends a cycle, put together before its last register: ready on the same tick as dtack_s
  reg  term_s = 1'b0, berr_only = 1'b0;
  always @(posedge c200m) begin
    term_s    <= !dtack_sync[0] || !berr_sync;
    berr_only <=  dtack_sync[0] && !berr_sync;
  end
  wire bg_s    = !bg_sync[1];
  wire as_seen = !as_sync[1];
  wire board_reset = !reset_sync[1];      // the board's /RESET is low, whoever pulls it

  // ------------------------------------------------------------------------------------------
  // The Pi's strobes (classic)
  // ------------------------------------------------------------------------------------------
  reg [1:0] rd_sync = 2'b00;
  reg [1:0] wr_sync = 2'b00;
  always @(posedge c200m) begin
    rd_sync <= {rd_sync[0], PI_RD};
    wr_sync <= {wr_sync[0], PI_WR};
  end
  wire rd_rising = !rd_sync[1] && rd_sync[0];
  wire wr_rising = !wr_sync[1] && wr_sync[0];

  // ------------------------------------------------------------------------------------------
  // Registers. status_cl is the classic status word's meaningful bit (bit 1, "reset released"; bit 0,
  // INIT, acts as a strobe); writes with bit 15 set (Card P's settings) are ignored.
  // ------------------------------------------------------------------------------------------
  reg       status_cl = 1'b0;             // power-up: the board held in reset, as the classic CPLD does
  reg       init_strobe = 1'b0;
  reg       stat_sel = 1'b0;              // a tick old when used: the Pi sets its lines up 20 ns or more before PI_WR
  reg       hi_scsi = 1'b0;               // a tick old when used: $580000-$5FFFFF (A23..A19 = 01011)

  always @(posedge c200m) begin
    stat_sel <= PI_A == REG_STATUS && !PI_D[15];
    hi_scsi  <= PI_D[7:3] == 5'b01011;
    init_strobe <= wr_rising && stat_sel && PI_D[0];
    if (wr_rising && stat_sel)
      status_cl <= PI_D[1];
  end

  // ------------------------------------------------------------------------------------------
  // Latch strobes (classic: combinational, transparent while the Pi's write strobe is high)
  // ------------------------------------------------------------------------------------------
  always @(*) begin
    LTCH_D_WR_U = PI_A == REG_DATA && PI_WR;
    LTCH_D_WR_L = PI_A == REG_DATA && PI_WR;
    LTCH_A_0    = PI_A == REG_ADDR_LO && PI_WR;
    LTCH_A_8    = PI_A == REG_ADDR_LO && PI_WR;
    LTCH_A_16   = PI_A == REG_ADDR_HI && PI_WR;
    LTCH_A_24   = PI_A == REG_ADDR_HI && PI_WR;
    LTCH_D_RD_OE_n = !(PI_A == REG_DATA && PI_RD);
  end

  // ------------------------------------------------------------------------------------------
  // Interrupt level (classic)
  // ------------------------------------------------------------------------------------------
  reg [2:0] ipl = 3'd0, ipl_1 = 3'd0, ipl_2 = 3'd0;
  reg       ipl_same = 1'b0;
  always @(posedge c200m) begin
    if (c8m_falling) begin
      ipl_1 <= ~M68K_IPL_n;
      ipl_2 <= ipl_1;
    end
    ipl_same <= ipl_2 == ipl_1;           // a tick old when used: ipl_2 is then what it was compared with
    if (ipl_same)
      ipl <= ipl_2;
    PI_IPL_ZERO <= ipl == 3'd0;
  end

  // ------------------------------------------------------------------------------------------
  // Stock mode from the programmer's Interrupt switch held through a reset (the Performer's way). Clocked by
  // C8M, which runs whenever the SE is on, so it works before the Pi has started or with no Pi at all.
  //   sw_hold:  /RESET low and /IPL2 low for four C8M clocks: let go of /BR and of our hold on /RESET now
  //   sw_stock: the reset ended with Interrupt still held: stay off the bus until the next reset
  // Interrupt let go before the reset ends: cancelled. Every reset begins by clearing sw_stock.
  // ------------------------------------------------------------------------------------------
  reg [2:0] rst_c8 = 3'b000;              // /RESET synchronised to C8M, and its last value
  reg [1:0] ipl2_c8 = 2'b11;
  reg [2:0] hold_cnt = 3'd0;
  always @(posedge M68K_CLK) begin
    rst_c8  <= {rst_c8[1:0], M68K_RESET_n};
    ipl2_c8 <= {ipl2_c8[0], M68K_IPL_n[2]};
    if (rst_c8[2] && !rst_c8[1])          // a reset begins: the card is back
      sw_stock <= 1'b0;
    if (!rst_c8[2] && rst_c8[1]) begin    // a reset ends
      if (sw_hold) sw_stock <= 1'b1;
      sw_hold <= 1'b0;
      hold_cnt <= 3'd0;
    end else if (ipl2_c8[1]) begin        // Interrupt not held: nothing armed
      sw_hold <= 1'b0;
      hold_cnt <= 3'd0;
    end else if (!rst_c8[1]) begin        // in a reset with Interrupt held
      if (hold_cnt == 3'd4) sw_hold <= 1'b1;
      else hold_cnt <= hold_cnt + 3'd1;
    end
  end
  wire sw_off = sw_hold || sw_stock;      // for the combinational overrides
  wire sw_stock_s = swst_sync[1];

  // ------------------------------------------------------------------------------------------
  // Arbitration
  // ------------------------------------------------------------------------------------------
  localparam A_REQ = 3'd0, A_TAKE = 3'd1, A_OWN = 3'd2, A_RST = 3'd3, A_STOCK = 3'd5;
  reg [2:0]  arb = A_REQ;
  reg        br_assert = 1'b1;            // power-up: /BR asserted (no clock needed); held while the card owns the bus
  reg        own_ok = 1'b0;               // the bus may be driven
  reg [1:0]  arb_cnt = 2'd0;
  wire       stock_mode = (arb == A_STOCK);
  // the bus is granted, idle and out of reset: one tick old when it is used, which nobody can overtake (the 68000
  // has given the bus up and stays off it while /BR is held)
  reg        take_ok = 1'b0;
  reg        take_done = 1'b0;            // two C8M edges since the bus was found granted and idle
  reg        to_stock = 1'b0;             // the Interrupt switch asks for stock mode (the lines are let go already)
  always @(posedge c200m)
  begin
    if (arb != A_TAKE) arb_cnt <= 2'd0;
    else if (c8m_rising) arb_cnt <= arb_cnt + 2'd1;
    take_done <= arb == A_TAKE && arb_cnt == 2'd2;
    to_stock <= sw_stock_s && arb != A_STOCK;
    take_ok <= bg_s && !as_seen && !dtack_s && !board_reset;
  end

  always @(posedge c200m) begin
    if (to_stock) begin
      arb <= A_STOCK;
      br_assert <= 1'b0;
      own_ok <= 1'b0;
    end else case (arb)
      A_REQ: begin                        // /BR held; after power-up or a reset, take the bus at /BG on an idle bus
        br_assert <= 1'b1;
        own_ok <= 1'b0;
        if (take_ok && !board_reset) begin
          arb <= A_TAKE;
        end
      end
      A_TAKE: begin                       // /BR still held; a C8M clock later the bus is ours
        if (board_reset)
          arb <= A_RST;
        else if (take_done) begin
          own_ok <= 1'b1;
          arb <= A_OWN;
        end
      end
      A_OWN: begin                        // /BR held for as long as the card owns the bus
        br_assert <= 1'b1;
        if (board_reset) begin   // a reset (ours or the SE's) resets the 68000 too
          own_ok <= 1'b0;
          arb <= A_RST;
        end
      end
      A_RST: begin                        // /BR held through the reset, nothing driven
        own_ok <= 1'b0;
        br_assert <= 1'b1;
        if (!board_reset) arb <= A_REQ;
      end
      A_STOCK: begin                      // the SE's own 68000 runs; every line three-stated
        br_assert <= 1'b0;
        own_ok <= 1'b0;
        if (!sw_stock_s) begin
          br_assert <= 1'b1;              // back to Aurora68: request the bus again
          arb <= board_reset ? A_RST : A_REQ;
        end
      end
      default: arb <= A_REQ;
    endcase
  end

  // open-drain drivers with combinational overrides that need no Pi clock (Interrupt through a reset)
  wire reset_req = !stock_mode && !status_cl;
  wire drv_br    = br_assert && !sw_off && !stock_mode;
  wire drv_reset = reset_req && !sw_off;
  assign M68K_BR_n    = drv_br    ? 1'b0 : 1'bz;
  assign M68K_RESET_n = drv_reset ? 1'b0 : 1'bz;
  wire bus_enable = own_ok && !sw_off;

  always @(posedge c200m)
    PI_RESET <= (reset_req && !sw_stock_s) ? 1'b1 : !board_reset;   // classic: "free" while we pull it

  // ------------------------------------------------------------------------------------------
  // The 68000 bus cycle
  // ------------------------------------------------------------------------------------------
  // Three small machines rather than one: the cycle itself, the 6800 part of a cycle (E and /VMA) and the hold after
  // it, each with its counts compared a tick ahead into a register, so that no tick has more than a few gates to do.
  // Until 18 December 2026 they were one, and Quartus gave it 97 MHz where the Pi's clock is 200.
  localparam S_IDLE = 3'd0, S_S1 = 3'd1, S_S2 = 3'd2, S_WAIT = 3'd3, S_S6 = 3'd4, S_S7 = 3'd5, S_S0 = 3'd6, S_VPA = 3'd7;
  localparam V_LOW = 2'd0, V_RISE = 2'd1, V_HIGH = 2'd2, V_FALL = 2'd3;
  reg [2:0]  state = S_IDLE;
  reg [1:0]  vstate = V_LOW;
  reg        op_req = 1'b0, op_rw = 1'b1, op_uds_n = 1'b1, op_lds_n = 1'b1, a0 = 1'b0;
  reg        a_oe = 1'b0, d_wr_oe = 1'b0;
  reg        last_berr = 1'b0;
  reg        as_r = 1'b1, uds_r = 1'b1, lds_r = 1'b1, rw_r = 1'b1, vma_r = 1'b1;

  // classic STATUS_BIT_INIT, or the bus lost in the middle of a cycle (a reset, stock mode): everything back to its
  // start, the Pi's wait ends. It comes a tick or two late: by then bus_enable has let go of a lost bus already, and
  // the kernel gives INIT at its start only, with no cycle running.
  wire       stop = init_strobe || (!own_ok && state != S_IDLE);
  wire       v_done = vstate == V_FALL && e_falling;
  reg        abort = 1'b0;
  reg        off = 1'b0;                  // the strobes off: in S7, and for an abort
  always @(posedge c200m) begin
    abort <= stop;
    off   <= stop || (state == S_S6 && c8m_falling) || v_done;
  end

  // Worked out a tick ahead for the cycle machine: each holds still for many ticks before the C8M edge that uses it
  reg        go = 1'b0;                   // a cycle asked for and the bus ours
  reg        ds_s1 = 1'b0;                // in S1 of a read: its data strobes fall with /AS
  always @(posedge c200m) begin
    go    <= op_req && own_ok && !abort;
    ds_s1 <= state == S_S1 && op_rw;
  end
  wire       ds_on = (ds_s1 && c8m_rising) || (state == S_S2 && c8m_falling);

  // E, for the 6800 cycles
  reg [2:0]  e_low_cnt = 3'd7;            // C8M falling edges since E fell (7: not known yet)
  reg [1:0]  e_hi_cnt = 2'd0;             // C8M rising edges since E rose, within a 6800 cycle
  reg        vma_ok = 1'b0;               // E low, with two or more clocks left before it rises
  reg        e_hi_last = 1'b0;            // the next C8M rising edge is the fourth with E high
  always @(posedge c200m) begin
    if (e_falling) e_low_cnt <= 3'd0;
    else if (c8m_falling && !e_s && e_low_cnt != 3'd7) e_low_cnt <= e_low_cnt + 3'd1;
    vma_ok <= !e_s && !e_low_cnt[2];
    if (vstate != V_HIGH) e_hi_cnt <= 2'd0;
    else if (c8m_rising) e_hi_cnt <= e_hi_cnt + 2'd1;
    e_hi_last <= e_hi_cnt == 2'd3;
  end

  // The 6800 part of a cycle, while the cycle machine waits in S_VPA: /VMA while E is low, two or more clocks before
  // E rises; the read latch open while E is high, until the fourth C8M rising edge (447 ns after E rose); over when E
  // falls (the VIA has taken a write's data)
  reg        v_arm = 1'b0;                // /VMA may fall on the next C8M falling edge
  always @(posedge c200m)
    v_arm <= state == S_VPA && vstate == V_LOW && vma_ok && !abort;
  wire       v_start = v_arm && c8m_falling;
  always @(posedge c200m)
    if (abort) vstate <= V_LOW;
    else case (vstate)
      V_LOW:  if (v_start) vstate <= V_RISE;
      V_RISE: if (e_rising) vstate <= V_HIGH;
      V_HIGH: if (c8m_rising && e_hi_last) vstate <= V_FALL;
      V_FALL: if (e_falling) vstate <= V_LOW;
    endcase

  // The hold: address and data stay HOLD_TICKS past the strobes (50 ns: a 68000's 30 and a Plus PAL's decode), then
  // are let go with the Pi's wait: the Pi's next latch writes (transparent while its strobe is high) can then never
  // reach the bus of the cycle that is ending (tb/tb_card_bbu.v: a fast Pi, and the IWM's write data hold)
  reg [HOLD_TICKS-1:0] hold_sr = 0;       // one bit walks along it, a place a tick
  wire       hold_end = hold_sr[HOLD_TICKS-1];    // the hold's last tick
  reg        hold_over = 1'b0;            // the hold is done
  reg        drop = 1'b0;                 // address, data and the Pi's wait let go: with hold_end, and for an abort
  always @(posedge c200m) begin
    if (abort) hold_sr <= 0;              // (or it would end the Pi's next wait)
    else hold_sr <= {hold_sr[HOLD_TICKS-2:0], state == S_S7};
    drop <= stop || hold_sr[HOLD_TICKS-2];
    if (state == S_S7) hold_over <= 1'b0;
    else if (hold_end) hold_over <= 1'b1;
  end

  // ------------------------------------------------------------------------------------------
  // The 4th state machine: onboard Z53C8003VSG SCSI controller ($580000-$5FFFFF, local to card)
  // ------------------------------------------------------------------------------------------
  localparam SC_IDLE = 2'd0, SC_SETUP = 2'd1, SC_STROBE = 2'd2, SC_HOLD = 2'd3;
  reg [1:0]  sc_state = SC_IDLE;
  reg        sc_req = 1'b0, sc_is_dack = 1'b0, sc_wr_oe = 1'b0;
  reg [2:0]  sc_a = 3'd0;
  reg        sc_cs_n = 1'b1, sc_dack_n = 1'b1, sc_ior_n = 1'b1, sc_iow_n = 1'b1, sc_rst_n = 1'b0;
  reg [5:0]  sc_cnt = 6'd0;
  reg        sc_go = 1'b0, sc_setup_end = 1'b0, sc_strb_end = 1'b0, sc_hold_end = 1'b0, sc_abort = 1'b0;
  wire       sc_stop = init_strobe || (!own_ok && sc_state != SC_IDLE) || (sc_req && (board_reset || stock_mode));

  always @(posedge c200m) begin
    sc_rst_n     <= !(board_reset || reset_req);
    sc_abort     <= sc_stop;
    sc_go        <= sc_req && own_ok && !sc_abort;
    sc_setup_end <= sc_state == SC_SETUP  && sc_cnt == 6'd2;
    sc_strb_end  <= sc_state == SC_STROBE && sc_cnt == 6'd34;
    sc_hold_end  <= sc_state == SC_HOLD   && sc_cnt == 6'd7;
  end

  wire       sc_rd_open = sc_state == SC_STROBE && op_rw && !sc_strb_end;
  wire       sc_tri     = sw_off || stock_mode;
  assign SCSI_CS_n    = sc_tri ? 1'bz : sc_cs_n;
  assign SCSI_DACK_n  = sc_tri ? 1'bz : sc_dack_n;
  assign SCSI_IOR_n   = sc_tri ? 1'bz : sc_ior_n;
  assign SCSI_IOW_n   = sc_tri ? 1'bz : sc_iow_n;
  assign SCSI_A0      = sc_tri ? 1'bz : sc_a[0];
  assign SCSI_A1      = sc_tri ? 1'bz : sc_a[1];
  assign SCSI_A2      = sc_tri ? 1'bz : sc_a[2];
  assign SCSI_RESET_n = sc_tri ? 1'bz : sc_rst_n;

  // The read latch: open through S5 and S6, while E is high, or during a local 53C80 read; closed on the tick leaving them
  always @(posedge c200m) begin
    LTCH_D_RD_U <= (state == S_S6 && !c8m_falling) || (vstate == V_HIGH && !(c8m_rising && e_hi_last)) || sc_rd_open;
    LTCH_D_RD_L <= (state == S_S6 && !c8m_falling) || (vstate == V_HIGH && !(c8m_rising && e_hi_last)) || sc_rd_open;
  end

  assign LTCH_A_OE_n    = !(a_oe && bus_enable);
  assign LTCH_D_WR_OE_n = !((d_wr_oe || sc_wr_oe) && bus_enable);
  assign M68K_AS_n  = bus_enable ? as_r  : 1'bz;
  assign M68K_UDS_n = bus_enable ? uds_r : 1'bz;
  assign M68K_LDS_n = bus_enable ? lds_r : 1'bz;
  assign M68K_RW    = bus_enable ? rw_r  : 1'bz;
  assign M68K_VMA_n = bus_enable ? vma_r : 1'bz;
  assign M68K_FC    = bus_enable ? 3'b101 : 3'bzzz;     // supervisor data, always; never 111 (docs/22 section 2)

  always @(posedge c200m) begin
    if (wr_rising) begin
      case (PI_A)
        REG_ADDR_LO: begin
          a0 <= PI_D[0];
          sc_a <= PI_D[6:4];
          sc_is_dack <= PI_D[9];
          PI_TXN_IN_PROGRESS <= 1'b1;
        end
        REG_ADDR_HI: begin
          if (hi_scsi) sc_req <= 1'b1;
          else op_req <= 1'b1;
          op_rw <= PI_D[9];
          op_uds_n <= PI_D[8] ? a0 : 1'b0;
          op_lds_n <= PI_D[8] ? !a0 : 1'b0;
        end
        default: ;
      endcase
    end

    if (drop || sc_hold_end || sc_abort) PI_TXN_IN_PROGRESS <= 1'b0;   // (the Pi may start its next transaction from here on)

    // onboard 53C80 cycle machine
    if (sc_abort) begin
      sc_state  <= SC_IDLE;
      sc_req    <= 1'b0;
      sc_cs_n   <= 1'b1;
      sc_dack_n <= 1'b1;
      sc_ior_n  <= 1'b1;
      sc_iow_n  <= 1'b1;
      sc_wr_oe  <= 1'b0;
      sc_cnt    <= 6'd0;
    end else begin
      case (sc_state)
        SC_IDLE: begin
          sc_cs_n   <= 1'b1;
          sc_dack_n <= 1'b1;
          sc_ior_n  <= 1'b1;
          sc_iow_n  <= 1'b1;
          sc_wr_oe  <= 1'b0;
          sc_cnt    <= 6'd0;
          if (sc_go) begin
            sc_req    <= 1'b0;
            sc_cs_n   <=  sc_is_dack;
            sc_dack_n <= !sc_is_dack;
            sc_wr_oe  <= !op_rw;
            sc_state  <= SC_SETUP;
          end
        end
        SC_SETUP: begin
          if (sc_setup_end) begin
            sc_ior_n <= !op_rw;
            sc_iow_n <=  op_rw;
            sc_cnt   <= 6'd0;
            sc_state <= SC_STROBE;
          end else begin
            sc_cnt <= sc_cnt + 6'd1;
          end
        end
        SC_STROBE: begin
          if (sc_strb_end) begin
            sc_cnt   <= 6'd0;
            sc_state <= SC_HOLD;      // U3 read latch closes here; /IOR stays low 5 ns more
          end else begin
            sc_cnt <= sc_cnt + 6'd1;
          end
        end
        SC_HOLD: begin
          sc_ior_n <= 1'b1;
          sc_iow_n <= 1'b1;
          if (sc_hold_end) begin
            sc_cs_n   <= 1'b1;
            sc_dack_n <= 1'b1;
            sc_wr_oe  <= 1'b0;
            sc_cnt    <= 6'd0;
            sc_state  <= SC_IDLE;
          end else begin
            sc_cnt <= sc_cnt + 6'd1;
          end
        end
      endcase
    end

    // strobes: each with the few signals it needs, outside the machine
    if (off) as_r <= 1'b1;
    else if (state == S_S1 && c8m_rising) as_r <= 1'b0;   // S2: /AS only ever falls here, on a C8M rising edge (C8M high)
    if (off) vma_r <= 1'b1;
    else if (v_start) vma_r <= 1'b0;
    if (off) begin
      uds_r <= 1'b1;
      lds_r <= 1'b1;
    end else if (ds_on) begin             // with /AS for a read, in S3 for a write
      uds_r <= op_uds_n;
      lds_r <= op_lds_n;
    end
    if (state == S_IDLE) rw_r <= !(go && c8m_falling && !op_rw && !abort);
    else if (abort) rw_r <= 1'b1;

    if (drop) begin
      d_wr_oe <= 1'b0;
      a_oe <= 1'b0;
    end

    if (abort) begin
      state <= S_IDLE;
      op_req <= 1'b0;
    end else begin
      case (state)
        S_IDLE: begin                     // S0, waiting for the Pi and for the bus
          if (go && c8m_falling) begin  // the falling edge that begins S1
            a_oe <= 1'b1;                 // address valid a half clock before /AS (docs/18 C2)
            state <= S_S1;
          end
        end
        S_S1: begin
          last_berr <= 1'b0;
          if (c8m_rising) begin
            d_wr_oe <= !op_rw;
            op_req <= 1'b0;
            state <= S_S2;
          end
        end
        S_S2: if (c8m_falling) state <= S_WAIT;   // S3
        S_WAIT: if (c8m_falling) begin    // S4 and wait states: terminations looked at on falling edges only
          if (term_s) state <= S_S6;
          else if (vpa_s)
            state <= S_VPA;
        end
        S_S6: begin
          last_berr <= berr_only;         // settled by now; term_s and berr_only may differ on the tick they change
          if (c8m_falling) state <= S_S7; // the falling edge entering S7: where a 68000 latches
        end
        S_VPA: if (v_done) state <= S_S7;       // a 6800 cycle: the machine above
        S_S7: state <= S_S0;              // strobes off one 5 ns tick after the latch closed (hold 0 ns): "off"
        S_S0: if (c8m_rising && hold_over) state <= S_IDLE;
      endcase
    end
  end

  // ------------------------------------------------------------------------------------------
  // Activity LED: on while /AS or an onboard 53C80 cycle is active
  // ------------------------------------------------------------------------------------------
  assign LED_ACT = !as_r || !sc_cs_n || !sc_dack_n;

  // ------------------------------------------------------------------------------------------
  // Status read: bits 15-13 the interrupt level (classic), 12-8 the card's flags, 7-0 its inputs
  // (bit 2 = M68K_SCSI_DRQ synchronised, for fast status inspection)
  // ------------------------------------------------------------------------------------------
  reg [15:0] data_out;                  // (no power-up value: bit 12, the identity, is a constant)
  always @(posedge c200m) begin
    if (rd_rising && PI_A == REG_STATUS)
      data_out <= {ipl, 1'b1, own_ok, stock_mode, last_berr, board_reset, 5'd0, sc_drq_s, sw_stock_s, 1'b1};
  end
  assign PI_D = (PI_A == REG_STATUS && PI_RD) ? data_out : 16'bz;

  initial begin
    PI_TXN_IN_PROGRESS = 1'b0; PI_IPL_ZERO = 1'b0; PI_RESET = 1'b0;
    LTCH_D_RD_U = 1'b0; LTCH_D_RD_L = 1'b0;
  end
endmodule
