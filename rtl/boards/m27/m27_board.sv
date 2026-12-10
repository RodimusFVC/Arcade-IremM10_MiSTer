//============================================================================
//  m27_board.sv - Irem M-27 main board + M-37B sound board (Red Alert, WW III, Panther, Demoneye-X)
//  Copyright (C) 2026 Rodimus
//
//  Variants: 5 Red Alert, 6 WW III, 7 Panther, 8 Demoneye-X. 12.5 MHz XTAL; clk = 4 x XTAL (pll_switch set 0):
//  main 6502 = clk / 64, M-37B 6502 = clk / 48, AY = clk / 24, pixel = clk / 8.
//  No schematics on file: the raster (400 x 260, 256 x 240 shown) is a stand-in #unverified.
//  Based on MAME irem/redalert.cpp, irem/redalert_v.cpp and irem/redalert_a.cpp (Mike Balfour, BSD-3-Clause)
//
//  Pools: t65_0 = main 6502, t65_1 = M-37B sound 6502, ay8910_0 = M-37B AY, z80pa85_0 = UE-17B 8085 voice CPU (Red
//  Alert), hc55516_0 = its CVSD; dsnd_0 = M-37B analog sounds; Demoneye-X sound board: m680x_0 = MC6802, pia6821_0,
//  ay8910_0 / ay8910_1; rom0 = main program (CPU 0x5000-0xBFFF -> 0x0000, 0xF000-0xFFFF -> 0x3000), rom1 =
//  sound program (CPU 0x7000-0x7FFF -> 0x7000-0x77FF) and voice program (0x0000-0x3FFF -> 0x7800), time-shared clock
//  by clock; rom3 = colour PROM. RAM block 0 = work RAM 0x0000-0x1FFF (port B = hiscore), 1 = bitmap 0x2000-0x3FFF, 2 = character RAM
//  0x4000 (4K; Demoneye-X 8K), 3 = bitmap colour RAM (1K x 3, written with C050 on every bitmap write), 4 = sound RAM,
//  5 = voice RAM.
//
//  Video: per 8-pixel column c = 31 - x / 8: bitmap byte {c, y}, bitmap colour and character code at {c, y / 8}.
//  Character data: code bit 7 = 1 -> planes at 0x400 / 0xC00, else plane 0 off (Demoneye-X: 0x000) and plane 1 at
//  0x800, both + {code[6:0], y[2:0]}; Demoneye-X codes at 0x1000. Pixel: planes 0 (a01 = 0), or a set bitmap bit
//  under a code with bits 7:6 = 11 -> bitmap colour if the bit is set, else the background; otherwise PROM
//  {code[7:1], a01}. Flip = C040 bit 2 (inverted on WW III / Panther), CRT Flip = both reads at (255 - x, 255 - y).
//  UE-17B voice (Red Alert): 8085 at 3 MHz (6 MHz XTAL / 2), C060 bits 6:3 -> the latch it reads at C000, bit 7 low ->
//  RST 7.5; SID = the CVSD clock (XTAL / 256), SOD = the CVSD data bit.
//  Demoneye-X sound board: MC6802 at 3.579545 MHz (E = 895 kHz), ROM 2000-3FFF, PIA 0500-0503 (A15:14 not decoded), on-chip
//  RAM; C030 = latch (port A of the second AY) + NMI; PIA CB1 = the 555 IRQ timer, IRQB -> IRQ; port B = AY control latch
//  (bits 1:0 operation, bit 4 / 5 = AY 1 / AY 2), a port A output-register write runs it with the written byte (0 data
//  write, 1 read into the port A input latch, 3 address). Two AY-3-8910 at the crystal / 2. The M-37B 6502 is held reset.
//  M-37B analog sounds: dsnd_0 runs them from the MRA's index-5 program (tools/dsnd_m37b.py); sources 0 = AY port B (the
//  analog triggers), 1 bit 0 = AY channel C's noise (its volume index is not 0).
//  Demoneye-X extra layer (C060-C063 + C070 writes): no schematic; the reference driver's layer (the game is marked not
//  working there and this layer imperfect), see the video section.
//  Panther's gun-range lever: C070 reads the top level's lever value (stick up / down, holds; 0x80 at rest).
//
//  Redistribution and use in source and synthesized forms, with or without modification, are permitted
//  provided that the above copyright notice is retained. THIS SOFTWARE IS PROVIDED "AS IS" WITHOUT WARRANTY.
//============================================================================

module m27_board
(
    input  logic        clk,
    input  logic        reset,
    input  logic        pause,
    input  logic  [7:0] variant,
    output logic        ce_pix,

    input  logic [47:0] in_ports,
    input  logic  [7:0] lever,              // Panther: gun-range lever, read at C070

    output chip_pool_pkg::t65_i_t     t65_0_i,
    input  chip_pool_pkg::t65_o_t     t65_0_o,
    output chip_pool_pkg::t65_i_t     t65_1_i,
    input  chip_pool_pkg::t65_o_t     t65_1_o,
    output chip_pool_pkg::ay8910_i_t  ay8910_0_i,
    input  chip_pool_pkg::ay8910_o_t  ay8910_0_o,
    output chip_pool_pkg::z80pa85_i_t z80pa85_0_i,
    input  chip_pool_pkg::z80pa85_o_t z80pa85_0_o,
    output chip_pool_pkg::hc55516_i_t hc55516_0_i,
    input  chip_pool_pkg::hc55516_o_t hc55516_0_o,
    output chip_pool_pkg::m680x_i_t   m680x_0_i,
    input  chip_pool_pkg::m680x_o_t   m680x_0_o,
    output chip_pool_pkg::ay8910_i_t  ay8910_1_i,
    input  chip_pool_pkg::ay8910_o_t  ay8910_1_o,
    output chip_pool_pkg::pia6821_i_t pia6821_0_i,
    input  chip_pool_pkg::pia6821_o_t pia6821_0_o,
    output chip_pool_pkg::dsnd_i_t    dsnd_0_i,
    input  chip_pool_pkg::dsnd_o_t    dsnd_0_o,

    output logic [15:0] rom0_a,
    input  logic  [7:0] rom0_d,
    output logic [15:0] rom1_a,
    input  logic  [7:0] rom1_d,
    output logic  [8:0] rom3_a,
    input  logic  [7:0] rom3_d,

    input  logic        crt_flip,
    input  logic  [3:0] h_adj,
    input  logic  [3:0] v_adj,

    output logic  [7:0] video_r,
    output logic  [7:0] video_g,
    output logic  [7:0] video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hblank,
    output logic        video_vblank,

    output logic signed [15:0] audio,

    input  logic [15:0] hs_address,
    input  logic  [7:0] hs_data_in,
    output logic  [7:0] hs_data_out,
    input  logic        hs_write,

    output ram_pool_pkg::pram_i_t [5:0] pr_i,
    input  ram_pool_pkg::pram_o_t [5:0] pr_o
);

wire ww3      = variant == 8'd6;
wire panther  = variant == 8'd7;
wire demoneye = variant == 8'd8;
wire voice    = variant == 8'd5;            // UE-17B voice board: Red Alert only

wire  [7:0] p_key1 = in_ports[7:0];            // KEY1 (C010)
wire  [7:0] p_key2 = in_ports[15:8];           // KEY2 (C020); bit 0 = sound handshake (board)
wire  [7:0] p_dsw  = in_ports[23:16];          // DSW (C000)
wire  [2:0] p_coin = in_ports[26:24];          // COIN: coin 1, coin 2, service -> NMI

//------------------------------------------------------------------ clocks
logic [2:0] ph;                                // pixel phase: one pixel = 8 clocks
logic [5:0] cdiv;                              // main 6502: 64 clocks
logic [5:0] sdiv;                              // sound 6502: 48 clocks
logic [4:0] adiv;                              // AY: 24 clocks
wire        cpu_en = cdiv == 6'd63 && !pause;
wire        snd_en = sdiv == 6'd47 && !pause;

always_ff @(posedge clk) begin
    ph   <= ph + 3'd1;
    cdiv <= cdiv + 6'd1;
    sdiv <= sdiv == 6'd47 ? 6'd0 : sdiv + 6'd1;
    adiv <= adiv == 5'd23 ? 5'd0 : adiv + 5'd1;
    if (reset) begin
        ph   <= 3'd0;
        cdiv <= 6'd0;
        sdiv <= 6'd0;
        adiv <= 5'd0;
    end
end

//------------------------------------------------------------------ raster (stand-in): 400 x 260, x 0-255, y 8-247
logic [8:0] hc, vc;
wire  [8:0] hs_at = 9'd300 + {{5{h_adj[3]}}, h_adj};
wire  [8:0] vs_at = 9'd250 + {{5{v_adj[3]}}, v_adj};

always_ff @(posedge clk) begin
    if (ph == 3'd7) begin
        hc <= hc == 9'd399 ? 9'd0 : hc + 9'd1;
        if (hc == 9'd399) vc <= vc == 9'd259 ? 9'd0 : vc + 9'd1;
    end
    if (reset) {hc, vc} <= '0;
end
wire vblank_start = ph == 3'd7 && hc == 9'd399 && vc == 9'd247;

//------------------------------------------------------------------ main CPU bus
wire [15:0] a  = t65_0_o.a;
wire        rd = t65_0_o.rw;
wire  [7:0] dw = t65_0_o.dout;

wire sel_ram = a[15:13] == 3'b000;                               // 0000-1FFF
wire sel_bmp = a[15:13] == 3'b001;                               // 2000-3FFF
wire sel_chr = a[15:12] == 4'h4 || (demoneye && a[15:12] == 4'h5);
wire sel_rom = !sel_chr && a >= 16'h5000 && a < 16'hC000;        // 5000-BFFF (Demoneye-X 6000-BFFF)
wire sel_hi  = a[15:12] == 4'hF;                                 // F000-FFFF = 8000-8FFF
wire sel_io  = a[15:12] == 4'hC;                                 // C000-CFFF, register = A6:4
wire [2:0] io = a[6:4];

assign rom0_a = sel_hi ? {4'h3, a[11:0]} : a - 16'h5000;

wire wr_cyc = cpu_en && !rd;

logic       snd_hs;                            // C030 write sets it, the sound CPU's AY read clears it
logic [7:0] vctrl;                             // C040
logic [2:0] bcolor;                            // C050

logic [7:0] di;
always_ff @(posedge clk) begin
    di <= sel_ram ? pr_o[0].a_q :
          sel_bmp ? pr_o[1].a_q :
          sel_chr ? pr_o[2].a_q :
          (sel_rom | sel_hi) ? rom0_d :
          (sel_io && io == 3'd0) ? p_dsw :
          (sel_io && io == 3'd1) ? p_key1 :
          (sel_io && io == 3'd2) ? {p_key2[7:1], snd_hs} :
          (sel_io && io == 3'd7) ? (panther ? lever : vc[7:0]) : 8'h00;
end

// IRQ: set at the start of vblank, cleared by any access to C070
logic irq;
always_ff @(posedge clk) begin
    if (vblank_start) irq <= 1'b1;
    if (cpu_en && sel_io && io == 3'd7) irq <= 1'b0;
    if (reset) irq <= 1'b0;
end

// NMI: the coin inputs pull it low when they are released and let it go when one is pressed (edge-triggered CPU)
logic       nmi_n;
logic [2:0] coin_d;
always_ff @(posedge clk) begin
    coin_d <= p_coin;
    if (|p_coin && ~|coin_d) nmi_n <= 1'b1;
    if (~|p_coin && |coin_d) nmi_n <= 1'b0;
    if (reset) begin
        nmi_n  <= 1'b1;
        coin_d <= 3'd0;
    end
end

assign t65_0_i.res_n  = ~reset;
assign t65_0_i.enable = cpu_en;
assign t65_0_i.rdy    = 1'b1;
assign t65_0_i.irq_n  = ~irq;
assign t65_0_i.nmi_n  = nmi_n;
assign t65_0_i.di     = di;

// C030 sound command, C040 video control, C050 bitmap colour
logic [7:0] snd_cmd;
logic [7:0] vcmd;                              // C060 voice command (Red Alert)
logic [7:0] ov_reg [0:3];                      // Demoneye-X extra layer: 0 x, 1 control, 2 bank, 3 unused
logic [7:0] ov_y;
logic       snd_nmi_req;
always_ff @(posedge clk) begin
    snd_nmi_req <= 1'b0;
    if (wr_cyc && sel_io) begin
        if (io == 3'd3) begin
            snd_cmd     <= dw;
            snd_nmi_req <= !dw[7] && !demoneye;
        end
        if (io == 3'd4) vctrl  <= dw;
        if (io == 3'd5) bcolor <= dw[2:0];
        if (io == 3'd6 && voice) vcmd <= dw;
        if (io == 3'd6 && demoneye && a[3:2] == 2'd0) ov_reg[a[1:0]] <= dw;   // C060-C063: extra layer
        if (io == 3'd7 && demoneye) ov_y <= dw;                               // C070 write: its y
    end
    if (reset) begin
        snd_cmd <= 8'd0;
        vctrl   <= 8'd0;
        bcolor  <= 3'd0;
        vcmd    <= 8'hFF;
        ov_reg[0] <= 8'd0;
        ov_reg[1] <= 8'd0;
        ov_reg[2] <= 8'd0;
        ov_reg[3] <= 8'd0;
        ov_y    <= 8'd0;
    end
end

//------------------------------------------------------------------ video
wire       normal = demoneye ? !vctrl[2] : (vctrl[2] ^ (ww3 | panther));
wire       mirror = !normal ^ crt_flip;
wire [7:0] sx     = mirror ? ~hc[7:0] : hc[7:0];
wire [7:0] sy     = mirror ? ~vc[7:0] : vc[7:0];
wire [4:0] col    = 5'd31 - sx[7:3];

// pixel pipeline inside the 8-clock slot: ph 0 bitmap / colour / code, ph 2 plane 0, ph 4 plane 1, ph 6 PROM
logic [7:0] code_q, bmp_q, d1_q, d2_q;
logic [2:0] bcol_q, bit_q;
wire  [9:0] cbase = {code_q[6:0], sy[2:0]};
logic [12:0] chr_a;
// Demoneye-X extra layer (the reference driver's; no schematic): a w x w block (w = 4 / 8) of 8 x 8 tiles,
// 3 planes at char RAM base, +0x400, +0x800 (base = 0x1400 + 0x20 x control bit 4 + 0x100 x bank[1:0]), tile
// (u >> 3) x 8 + (v >> 3), row v & 7, bit u & 7, with u = 8w - (x - X), v = 8w - (y - Y), drawn where the 3-bit pixel is
// not 0, in the bitmap palette, over everything. Each line's 24 bytes are fetched in the blanking before it (hc 256-279)
// into ov_buf. The reference draws it unflipped; here it follows the board flip with the other layers.
wire [7:0] ov_ctrl = ov_reg[1];
wire [6:0] ov_w8   = ov_ctrl[1] ? 7'd64 : 7'd32;
wire [8:0] vn      = vc == 9'd259 ? 9'd0 : vc + 9'd1;                   // the line being fetched for
wire [7:0] syn     = mirror ? ~vn[7:0] : vn[7:0];
wire [8:0] ov_dy   = {1'b0, syn} - {1'b0, ov_y};
wire       ov_rown = ov_dy >= 9'd1 && ov_dy <= {2'b00, ov_w8};
wire [5:0] ov_v    = 6'(ov_w8 - ov_dy[6:0]);
wire [4:0] ov_k    = hc[4:0];                                            // fetch: plane = k / 8, tile column = k % 8
wire       ov_fetch = demoneye && hc >= 9'd256 && hc < 9'd280;
wire [12:0] ov_base = 13'h1400 + {7'd0, ov_ctrl[4], 5'd0} + {3'd0, ov_reg[2][1:0], 8'd0};
wire [12:0] ov_a    = ov_base + {1'b0, ov_k[4:3] == 2'd2, ov_k[4:3] == 2'd1, 1'b0, ov_k[2:0], ov_v[5:3], ov_v[2:0]};

always_comb begin
    if (ov_fetch) chr_a = ov_a;
    else case (ph)
    3'd0, 3'd1: chr_a = {demoneye, 2'b00, col, sy[7:3]};                 // code
    3'd2, 3'd3: chr_a = {1'b0, code_q[7] ? 2'b01 : 2'b00, cbase};        // plane 0 (0x400 / 0x000)
    default:    chr_a = {1'b0, code_q[7] ? 2'b11 : 2'b10, cbase};        // plane 1 (0xC00 / 0x800)
    endcase
end

logic [7:0] ov_buf [0:23];
logic       ov_row;
always_ff @(posedge clk) begin
    if (ov_fetch && ph == 3'd2) ov_buf[ov_k] <= pr_o[2].b_q;            // address from ph 0, one clock to q
    if (hc == 9'd280 && ph == 3'd0) ov_row <= ov_rown && ov_ctrl[0];
    if (reset) ov_row <= 1'b0;
end

wire [8:0] ov_dx  = {1'b0, sx} - {1'b0, ov_reg[0]};
wire       ov_col = ov_dx >= 9'd1 && ov_dx <= {2'b00, ov_w8};
wire [5:0] ov_u   = 6'(ov_w8 - ov_dx[6:0]);
wire [2:0] ov_ccc = {ov_buf[{2'd0, ov_u[5:3]}][ov_u[2:0]], ov_buf[{2'd1, ov_u[5:3]}][ov_u[2:0]],
                     ov_buf[{2'd2, ov_u[5:3]}][ov_u[2:0]]};
wire       ov_on  = demoneye && ov_row && ov_col && ov_ccc != 3'd0;

always_ff @(posedge clk) begin
    case (ph)
    3'd1: begin
        code_q <= pr_o[2].b_q;
        bmp_q  <= pr_o[1].b_q;
        bcol_q <= pr_o[3].b_q[2:0];
        bit_q  <= 3'd7 - sx[2:0];
    end
    3'd3: d1_q <= (code_q[7] || demoneye) ? pr_o[2].b_q : 8'h00;
    3'd5: d2_q <= pr_o[2].b_q;
    default: ;
    endcase
end

wire       bmp_bit = bmp_q[bit_q];
wire [1:0] a01     = {d2_q[bit_q], d1_q[bit_q]};
wire       use_bmp = a01 == 2'b00 || (bmp_bit && code_q[7:6] == 2'b11);
assign rom3_a = {code_q[7:1], a01};

// colour levels of the resistor networks (chars: 390 / 220 / 180 and 220 / 100 Ohm into 470; bitmap 100 Ohm)
function automatic [7:0] rg_lvl(input logic [2:0] v);
    case (v)
    3'd0: rg_lvl = 8'd0;   3'd1: rg_lvl = 8'd51;  3'd2: rg_lvl = 8'd90;  3'd3: rg_lvl = 8'd140;
    3'd4: rg_lvl = 8'd110; 3'd5: rg_lvl = 8'd160; 3'd6: rg_lvl = 8'd200; 3'd7: rg_lvl = 8'd250;
    endcase
endfunction
function automatic [7:0] b_lvl(input logic [1:0] v);
    case (v)
    2'd0: b_lvl = 8'd0; 2'd1: b_lvl = 8'd80; 2'd2: b_lvl = 8'd175; 2'd3: b_lvl = 8'd255;
    endcase
endfunction

logic [7:0] pr, pg, pb;
always_comb begin
    if (ov_on) begin                           // Demoneye-X extra layer: bitmap palette
        pr = ov_ccc[2] ? 8'd0 : 8'd241;
        pg = ov_ccc[1] ? 8'd0 : 8'd241;
        pb = ov_ccc[0] ? 8'd0 : 8'd241;
    end else if (use_bmp) begin
        if (bmp_bit) begin                     // a colour bit lights its gun when it is CLEAR (241 = 100 Ohm level)
            pr = bcol_q[2] ? 8'd0 : 8'd241;
            pg = bcol_q[1] ? 8'd0 : 8'd241;
            pb = bcol_q[0] ? 8'd0 : 8'd241;
        end else if (panther || demoneye) begin
            {pr, pg, pb} = 24'h000000;
        end else begin
            {pr, pg, pb} = {8'd87, 8'd132, 8'd132};
        end
    end else if (panther) begin
        pr = rom3_d[2] ? 8'd241 : 8'd0;        // Panther: PROM bits 2:0 drive the bitmap-level guns
        pg = rom3_d[1] ? 8'd241 : 8'd0;
        pb = rom3_d[0] ? 8'd241 : 8'd0;
    end else begin
        pr = rg_lvl({rom3_d[4], rom3_d[6], rom3_d[2]});
        pg = rg_lvl({rom3_d[5], rom3_d[3], rom3_d[1]});
        pb = b_lvl({rom3_d[7], rom3_d[0]});
    end
end

always_ff @(posedge clk) begin
    ce_pix <= ph == 3'd7;
    if (ph == 3'd7) begin
        video_r      <= pr;
        video_g      <= pg;
        video_b      <= pb;
        video_hblank <= hc >= 9'd256;
        video_vblank <= vc < 9'd8 || vc >= 9'd248;
        video_hs     <= hc >= hs_at && hc < hs_at + 9'd32;
        video_vs     <= vc >= vs_at && vc < vs_at + 9'd3;
    end
end

//------------------------------------------------------------------ M-37B sound board
wire [15:0] sa  = t65_1_o.a;
wire        srd = t65_1_o.rw;
wire  [7:0] sdw = t65_1_o.dout;
wire [2:0]  sblk = sa[14:12];                              // 32K address space (A15 not decoded)

wire s_ram   = sblk == 3'd0;                               // 0000-03FF, mirrored to 0FFF
wire s_ay    = sblk == (panther ? 3'd2 : 3'd1);            // Panther: 2000-2FFF, else 1000-1FFF
wire s_rom   = sblk == 3'd7;                               // 7000-77FF, mirrored at 7800
wire s_wr    = snd_en && !srd;

// rom1 is shared: even clocks carry the sound CPU's address, odd clocks the voice CPU's; one clock to q
logic       r1_slot, r1_slot_d;
logic [7:0] snd_rom_q, vce_rom_q;
wire [15:0] va = z80pa85_0_o.a;
wire [15:0] da = m680x_0_o.a;                              // Demoneye-X 6802 (ROM 2000-3FFF -> store 0x7000)
assign rom1_a = r1_slot ? 16'h7800 + {2'b00, va[13:0]} : demoneye ? 16'h7000 + {3'b000, da[12:0]} : {5'b01110, sa[10:0]};
always_ff @(posedge clk) begin
    r1_slot   <= ~r1_slot;
    r1_slot_d <= r1_slot;
    if (r1_slot_d) vce_rom_q <= rom1_d;
    else           snd_rom_q <= rom1_d;
    if (reset) r1_slot <= 1'b0;
end

logic [7:0] ay_latch1, ay_latch2;
logic [7:0] sdi;
always_ff @(posedge clk) begin
    sdi <= s_ram ? pr_o[4].a_q :
           s_rom ? snd_rom_q :
           (s_ay && sa[0]) ? ay_latch1 : 8'h00;
end

// 555 astable IRQ: 869.0 us period, 18.7 us low; first IRQ one period after reset
logic [15:0] s_osc;
logic        s_irq;
always_ff @(posedge clk) begin
    if (!pause) begin
        s_osc <= s_osc == 16'd43450 ? 16'd0 : s_osc + 16'd1;
        if (s_osc == 16'd43450) s_irq <= 1'b1;
        if (s_osc == 16'd935)   s_irq <= 1'b0;
    end
    if (reset) begin
        s_osc <= 16'd0;
        s_irq <= 1'b0;
    end
end

// NMI: C030 with D7 low fires a 74121 (27K, 330 pF: about 6.2 us)
logic [8:0] s_nmi_cnt;
always_ff @(posedge clk) begin
    if (snd_nmi_req)              s_nmi_cnt <= 9'd312;
    else if (s_nmi_cnt != 9'd0)   s_nmi_cnt <= s_nmi_cnt - 9'd1;
    if (reset) s_nmi_cnt <= 9'd0;
end

assign t65_1_i.res_n  = ~reset && !demoneye;
assign t65_1_i.enable = snd_en;
assign t65_1_i.rdy    = 1'b1;
assign t65_1_i.irq_n  = ~s_irq;
assign t65_1_i.nmi_n  = s_nmi_cnt == 9'd0;
assign t65_1_i.di     = sdi;

// AY bus: a write to x000 drives BDIR / BC1 = D1 / D0 with the data from the x001 latch for 4 clocks
// (BC2 is pulled high); a read (BC1 alone) copies the AY data to the x001 read latch and clears the handshake
logic [1:0] ay_op;
logic [2:0] ay_cnt;
always_ff @(posedge clk) begin
    if (s_wr && s_ay && sa[0]) ay_latch2 <= sdw;
    if (s_wr && s_ay && !sa[0]) begin
        ay_op  <= sdw[1:0];
        ay_cnt <= 3'd4;
    end else if (ay_cnt != 3'd0) begin
        ay_cnt <= ay_cnt - 3'd1;
        if (ay_cnt == 3'd2 && ay_op == 2'b01) ay_latch1 <= ay8910_0_o.dout;
    end
    if (wr_cyc && sel_io && io == 3'd3) snd_hs <= 1'b1;
    if (ay_cnt == 3'd2 && ay_op == 2'b01) snd_hs <= 1'b0;
    if (reset) begin
        ay_cnt    <= 3'd0;
        ay_op     <= 2'b00;
        ay_latch1 <= 8'd0;
        ay_latch2 <= 8'd0;
        snd_hs    <= 1'b0;
    end
end


//------------------------------------------------------------------ Demoneye-X sound board
// cen4 = 3.579545 MHz from 50 MHz (24-bit accumulator); the AYs run on every other enable
logic [23:0] d_acc;
logic        d_cen4, d_ay_ph, d_ay_ce;
always_ff @(posedge clk) begin
    d_cen4  <= 1'b0;
    d_ay_ce <= 1'b0;
    if (!pause) begin
        {d_cen4, d_acc} <= {1'b0, d_acc} + 25'd1201096;
        if (d_cen4) begin
            d_ay_ph <= ~d_ay_ph;
            d_ay_ce <= d_ay_ph;
        end
    end
    if (reset || !demoneye) begin
        d_acc   <= 24'd0;
        d_ay_ph <= 1'b0;
    end
end

// bus: one strobe per E cycle at its end (E high, Q low), where the CPU samples its data; decodes qualified by x_cs
wire       d_bus    = d_cen4 && m680x_0_o.e && !m680x_0_o.q;
wire       d_rw     = m680x_0_o.rw;
wire [7:0] d_dout   = m680x_0_o.dout;
wire       d_pia_cs = m680x_0_o.x_cs && da[13:2] == 12'h140;           // 0500-0503
wire       d_rom_cs = m680x_0_o.x_cs && da[13];                        // 2000-3FFF
wire       d_wr     = d_bus && !d_rw;

// NMI: a command write pulses it (8 us)
logic [8:0] d_nmi_cnt;
always_ff @(posedge clk) begin
    if (wr_cyc && sel_io && io == 3'd3 && demoneye) d_nmi_cnt <= 9'd400;
    else if (d_nmi_cnt != 9'd0)                       d_nmi_cnt <= d_nmi_cnt - 9'd1;
    if (reset) d_nmi_cnt <= 9'd0;
end

// AY access through the PIA: CRA bit 2 tracked from the CPU's writes (port A writes with it set = output register)
logic       d_cra2;
logic [1:0] d_op, d_sel;
logic [2:0] d_cnt;
logic [7:0] d_data, d_latch2;
always_ff @(posedge clk) begin
    if (d_wr && d_pia_cs && da[1:0] == 2'd1) d_cra2 <= d_dout[2];
    if (d_wr && d_pia_cs && da[1:0] == 2'd0 && d_cra2) begin
        d_op   <= pia6821_0_o.pb_o[1:0];
        d_sel  <= pia6821_0_o.pb_o[5:4];
        d_data <= d_dout;
        d_cnt  <= 3'd4;
    end else if (d_cnt != 3'd0) begin
        d_cnt <= d_cnt - 3'd1;
        if (d_cnt == 3'd2 && d_op == 2'b01)                 // read: the second AY wins when both are selected
            d_latch2 <= d_sel[1] ? ay8910_0_o.dout : d_sel[0] ? ay8910_1_o.dout : d_latch2;
    end
    if (reset) begin
        d_cra2   <= 1'b0;
        d_cnt    <= 3'd0;
        d_op     <= 2'd0;
        d_sel    <= 2'd0;
        d_data   <= 8'd0;
        d_latch2 <= 8'd0;
    end
end

logic [7:0] d_din;
always_ff @(posedge clk)
    d_din <= d_rom_cs ? snd_rom_q : d_pia_cs ? pia6821_0_o.dout : 8'hFF;

always_comb begin
    m680x_0_i         = '0;
    m680x_0_i.reset_n = !reset && demoneye;
    m680x_0_i.halt_n  = 1'b1;
    m680x_0_i.mr      = 1'b1;
    m680x_0_i.re      = 1'b1;                              // on-chip RAM 0000-007F
    m680x_0_i.irq_n   = !pia6821_0_o.irqb;
    m680x_0_i.nmi_n   = d_nmi_cnt == 9'd0;
    m680x_0_i.irq2_n  = 1'b1;
    m680x_0_i.is3_n   = 1'b1;
    m680x_0_i.cen4    = d_cen4;
    m680x_0_i.d       = d_din;
    m680x_0_i.rom_d   = 8'hFF;
end

always_comb begin
    pia6821_0_i         = '0;
    pia6821_0_i.rst     = reset || !demoneye;
    pia6821_0_i.ce      = d_bus;
    pia6821_0_i.cs      = d_pia_cs;
    pia6821_0_i.rw      = d_rw;
    pia6821_0_i.rs      = da[1:0];
    pia6821_0_i.din     = d_dout;
    pia6821_0_i.pa_i    = d_latch2;                        // port A reads the AY read latch
    pia6821_0_i.pa_pins = 1'b1;
    pia6821_0_i.ca2_i   = 1'b1;
    pia6821_0_i.cb1     = !s_irq;                          // the 555 timer's low pulse
    pia6821_0_i.cb2_i   = 1'b1;
end

// the first AY (no port users); the second is ay8910_0 (port A = the command latch)
always_comb begin
    ay8910_1_i        = '0;
    ay8910_1_i.rst    = reset || !demoneye;
    ay8910_1_i.ce     = d_ay_ce;
    ay8910_1_i.sel    = 1'b1;
    ay8910_1_i.bc2    = 1'b1;
    ay8910_1_i.bdir   = d_cnt != 3'd0 && d_sel[0] && d_op[1];
    ay8910_1_i.bc1    = d_cnt != 3'd0 && d_sel[0] && d_op[0];
    ay8910_1_i.din    = d_data;
    ay8910_1_i.ioa_in = 8'hFF;
    ay8910_1_i.iob_in = 8'hFF;
end

// the M-37B AY, or Demoneye-X's second AY
always_comb begin
    ay8910_0_i        = '0;
    ay8910_0_i.rst    = reset;
    ay8910_0_i.sel    = 1'b1;
    ay8910_0_i.bc2    = 1'b1;
    ay8910_0_i.ce     = demoneye ? d_ay_ce : adiv == 5'd23 && !pause;
    ay8910_0_i.bdir   = demoneye ? d_cnt != 3'd0 && d_sel[1] && d_op[1] : ay_cnt != 3'd0 && ay_op[1];
    ay8910_0_i.bc1    = demoneye ? d_cnt != 3'd0 && d_sel[1] && d_op[0] : ay_cnt != 3'd0 && ay_op[0];
    ay8910_0_i.din    = demoneye ? d_data : ay_latch2;
    ay8910_0_i.ioa_in = snd_cmd;                           // port A = the sound command latch
    ay8910_0_i.iob_in = 8'hFF;                             // port B = analog sound triggers (outputs)
end

//------------------------------------------------------------------ UE-17B voice board (Red Alert)
// 6 MHz from 50 MHz (6 / 50 accumulator): alternate CEN_p / CEN_n = 3 MHz T-states; the CVSD clock = 6 MHz / 256
logic [5:0] v_acc;
logic       v_tick, v_phase;
logic [6:0] cvsd_div;
logic       cvsd_clk;
always_ff @(posedge clk) begin
    v_tick <= 1'b0;
    if (!pause) begin
        if (v_acc >= 6'd44) begin
            v_acc  <= v_acc - 6'd44;
            v_tick <= 1'b1;
        end else
            v_acc <= v_acc + 6'd6;
    end
    if (v_tick) begin
        v_phase  <= ~v_phase;
        cvsd_div <= cvsd_div + 7'd1;
        if (cvsd_div == 7'd127) cvsd_clk <= ~cvsd_clk;
    end
    if (reset) begin
        v_acc    <= 6'd0;
        v_phase  <= 1'b0;
        cvsd_div <= 7'd0;
        cvsd_clk <= 1'b0;
    end
end

wire v_rom   = va[15:14] == 2'b00;                           // 0000-3FFF
wire v_ram   = va[15:14] == 2'b10;                           // 8000-83FF, mirrored to BFFF
wire v_latch = va[15:14] == 2'b11;                           // C000: voice command bits 6:3
wire v_wr    = !z80pa85_0_o.mreq_n && !z80pa85_0_o.wr_n;

logic [7:0] vdi;
always_ff @(posedge clk)
    vdi <= v_rom ? vce_rom_q : v_ram ? pr_o[5].a_q : v_latch ? {4'd0, vcmd[6:3]} : 8'h00;

always_comb begin
    z80pa85_0_i        = '0;
    z80pa85_0_i.rst    = !voice;
    z80pa85_0_i.cen_p  = v_tick && !v_phase;
    z80pa85_0_i.cen_n  = v_tick && v_phase;
    z80pa85_0_i.wait_n = 1'b1;
    z80pa85_0_i.int_n  = 1'b1;
    z80pa85_0_i.nmi_n  = 1'b1;
    z80pa85_0_i.i8080  = 1'b1;
    z80pa85_0_i.i8085  = 1'b1;
    z80pa85_0_i.rim_d  = {cvsd_clk, 7'd0};               // SID = CVSD clock state
    z80pa85_0_i.rst75  = !vcmd[7];
    z80pa85_0_i.di     = vdi;
end

always_comb begin
    hc55516_0_i          = '0;
    hc55516_0_i.rst      = !voice;
    hc55516_0_i.cvsd_clk = cvsd_clk;
    hc55516_0_i.digit    = z80pa85_0_o.sod;
end

// M-37B analog sounds (engine program; off on Demoneye-X, which loads none)
assign dsnd_0_i.src = {48'd0, 7'd0, ay8910_0_o.ch_idx[14:10] != 5'd0, ay8910_0_o.iob_out};
wire signed [15:0] analog = demoneye ? 16'sd0 : dsnd_0_o.out;

// mix: AY channels A and B (channel C feeds the analog board), the CVSD and the analog sounds, half each
wire signed [15:0] ay_a  = ay8910_0_o.ch_val[15:0];         // two's complement
wire signed [15:0] ay_b  = ay8910_0_o.ch_val[31:16];
wire signed [15:0] cvsd  = voice ? hc55516_0_o.out : 16'sd0;
wire signed [17:0] mix   = 18'(ay_a) + 18'(ay_b) + 18'(cvsd) + 18'(analog);
wire signed [17:0] mix_h = mix >>> 1;
// Demoneye-X: both AYs, all six channels, a quarter each
wire signed [18:0] dmix  = 19'(ay_a) + 19'(ay_b) + 19'($signed(ay8910_0_o.ch_val[47:32])) +
                          19'($signed(ay8910_1_o.ch_val[15:0])) + 19'($signed(ay8910_1_o.ch_val[31:16])) +
                          19'($signed(ay8910_1_o.ch_val[47:32]));
wire signed [18:0] dmix_q = dmix >>> 2;
assign audio = demoneye ? (dmix_q > 19'sd32767 ? 16'sd32767 : dmix_q < -19'sd32768 ? -16'sd32768 : dmix_q[15:0]) :
               mix_h > 18'sd32767 ? 16'sd32767 : mix_h < -18'sd32768 ? -16'sd32768 : mix_h[15:0];

//------------------------------------------------------------------ RAM pool
always_comb begin
    pr_i = '0;
    // block 0: work RAM, port B = hiscore
    pr_i[0].a_addr = {3'd0, a[12:0]};
    pr_i[0].a_d    = dw;
    pr_i[0].a_we   = wr_cyc && sel_ram;
    pr_i[0].b_addr = {3'd0, hs_address[12:0]};
    pr_i[0].b_d    = hs_data_in;
    pr_i[0].b_we   = hs_write;
    // block 1: bitmap; block 3: its colour, written with C050 on every bitmap write
    pr_i[1].a_addr = {3'd0, a[12:0]};
    pr_i[1].a_d    = dw;
    pr_i[1].a_we   = wr_cyc && sel_bmp;
    pr_i[1].b_addr = {3'd0, col, sy};
    pr_i[3].a_addr = {6'd0, a[12:3]};
    pr_i[3].a_d    = {5'd0, bcolor};
    pr_i[3].a_we   = wr_cyc && sel_bmp;
    pr_i[3].b_addr = {6'd0, col, sy[7:3]};
    // block 2: character RAM
    pr_i[2].a_addr = {3'd0, a[12:0]};
    pr_i[2].a_d    = dw;
    pr_i[2].a_we   = wr_cyc && sel_chr;
    pr_i[2].b_addr = {3'd0, chr_a};
    // block 4: sound RAM
    pr_i[4].a_addr = {6'd0, sa[9:0]};
    pr_i[4].a_d    = sdw;
    pr_i[4].a_we   = s_wr && s_ram;
    // block 5: voice RAM
    pr_i[5].a_addr = {6'd0, va[9:0]};
    pr_i[5].a_d    = z80pa85_0_o.dout;
    pr_i[5].a_we   = v_wr && v_ram;
end
assign hs_data_out = pr_o[0].b_q;

endmodule
