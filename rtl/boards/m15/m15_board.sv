//============================================================================
//  m15_board.sv - Irem M-15 main board (Head On, Space Beam, Green Beret)
//  Copyright (C) 2026 Rodimus
//
//  Variant 4. 11.73 MHz XTAL; clk = 4 x XTAL (pll_switch set 1): pixel = clk / 8, 6502 = clk / 64.
//  No schematics on file.
//  Based on MAME irem/m10.cpp (Lee Taylor, Couriersud, BSD-3-Clause)
//
//  Pools: t65_0 = main 6502, dsnd_0 = sound engine; rom0 = program (CPU 0x1000-0x33FF -> 0x0000, 0xFC00-0xFFFF -> 0x0C00); RAM block 0 =
//  scratch RAM 0x0000-0x02FF (port B = hiscore), block 1 = video RAM 0x4000, block 2 = colour RAM 0x4800, block 3 =
//  character generator RAM 0x5000-0x57FF (ports B = display).
//
//  Video (unrotated raster, x 0-255 / y 0-255 as counted below): 32 x 32 opaque tiles of 8 x 8 drawn from the
//  character RAM, video RAM index (31 - x / 8) * 32 + y / 8, colour RAM bits 2:0. A set pixel of colour c lights
//  R = !c[2], G = !c[1], B = !c[0]; a clear one is black. Flip (A400 bit 2 low, cocktail only) and CRT Flip read
//  the tiles at (255 - x, 255 - y). 372 x 262 raster, visible x 0-255, y 16-239.
//
//  IRQ: one pulse per frame from the start of line 240 to pixel 80 of that line. Coin = NMI.
//
//  Sound: original sound source unavailable (no M-15S / M-24S schematic, no recordings); the M-10 sound board circuits
//  stand in, run by dsnd_0 from the MRA's index-5 program (tools/dsnd_m10.py); sources 0 = A400, 1 = A100.
//
//  Redistribution and use in source and synthesized forms, with or without modification, are permitted
//  provided that the above copyright notice is retained. THIS SOFTWARE IS PROVIDED "AS IS" WITHOUT WARRANTY.
//============================================================================

module m15_board
(
    input  logic        clk,
    input  logic        reset,
    input  logic        pause,
    output logic        ce_pix,

    input  logic [47:0] in_ports,

    output chip_pool_pkg::t65_i_t     t65_0_i,
    input  chip_pool_pkg::t65_o_t     t65_0_o,
    output chip_pool_pkg::dsnd_i_t    dsnd_0_i,
    input  chip_pool_pkg::dsnd_o_t    dsnd_0_o,

    output logic [15:0] rom0_a,
    input  logic  [7:0] rom0_d,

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

    output ram_pool_pkg::pram_i_t [3:0] pr_i,
    input  ram_pool_pkg::pram_o_t [3:0] pr_o
);

wire  [7:0] p_p1  = in_ports[7:0];             // P1 (A300)
wire  [7:0] p_p2  = in_ports[15:8];            // P2 (A000)
wire  [7:0] p_dsw = in_ports[23:16];           // DSW (A200)
wire        coin  = in_ports[24];              // FAKE bit 0: coin -> NMI
wire  [7:0] p_cab = in_ports[39:32];           // CAB: bit 0 cocktail, bit 1 demo sounds

//------------------------------------------------------------------ clocks
logic [2:0] ph;                                // pixel phase: one pixel = 8 clocks
logic [5:0] cdiv;                              // 6502 phase: one cycle = 64 clocks
wire        cpu_en = cdiv == 6'd63 && !pause;

always_ff @(posedge clk) begin
    ph   <= ph + 3'd1;
    cdiv <= cdiv + 6'd1;
    if (reset) begin
        ph   <= 3'd0;
        cdiv <= 6'd0;
    end
end

//------------------------------------------------------------------ CPU bus
wire [15:0] a  = t65_0_o.a;
wire        rd = t65_0_o.rw;
wire  [7:0] dw = t65_0_o.dout;

wire sel_ram  = a[15:10] == 6'b000000 && a[9:8] != 2'b11;   // 0000-02FF
wire sel_rom  = a >= 16'h1000 && a <= 16'h33FF;             // 1000-33FF
wire sel_vec  = a[15:10] == 6'b111111;                      // FC00-FFFF = 1C00-1FFF
wire sel_vram = a[15:10] == 6'b010000;                      // 4000-43FF
wire sel_cram = a[15:10] == 6'b010010;                      // 4800-4BFF
wire sel_gram = a[15:11] == 5'b01010;                       // 5000-57FF
wire sel_p2   = a == 16'hA000;
wire sel_dsw  = a == 16'hA200;
wire sel_p1   = a == 16'hA300;
wire sel_ctrl = a == 16'hA400;
wire sel_a100 = a == 16'hA100;                              // sound latch

assign rom0_a = sel_vec ? {4'd0, 2'b11, a[9:0]} : a - 16'h1000;

// one write per CPU cycle, at the enable (the T65 still holds this cycle's address and data)
wire wr_cyc = cpu_en && !rd;

logic [7:0] di;
always_ff @(posedge clk) begin
    di <= sel_ram             ? pr_o[0].a_q :
          (sel_rom | sel_vec) ? rom0_d      :
          sel_vram            ? pr_o[1].a_q :
          sel_cram            ? pr_o[2].a_q :
          sel_gram            ? pr_o[3].a_q :
          sel_p2              ? p_p2        :
          sel_dsw             ? p_dsw       :
          sel_p1              ? p_p1        : 8'h00;     // unmapped addresses read 0
end

// A400: bit 2 low = flip (cocktail cabinet only), bit 3 = demo mute; A100 = sound bits. Both latches go to the sound
// program (dsnd_0 sources 0 / 1).
logic       flip;
logic [7:0] ctrl, a100;
always_ff @(posedge clk) begin
    if (wr_cyc && sel_ctrl) begin
        ctrl <= dw;
        if (p_cab[0]) flip <= ~dw[2];
    end
    if (wr_cyc && sel_a100) a100 <= dw;
    if (reset) begin
        flip <= 1'b0;
        ctrl <= 8'hFF;
        a100 <= 8'h00;
    end
end

//------------------------------------------------------------------ raster: 372 x 262, visible x 0-255, y 16-239
logic [8:0] hc, vc;
wire  [8:0] hs_at = 9'd300 + {{5{h_adj[3]}}, h_adj};
wire  [8:0] vs_at = 9'd246 + {{5{v_adj[3]}}, v_adj};

always_ff @(posedge clk) begin
    if (ph == 3'd7) begin
        hc <= hc == 9'd371 ? 9'd0 : hc + 9'd1;
        if (hc == 9'd371) vc <= vc == 9'd261 ? 9'd0 : vc + 9'd1;
    end
    if (reset) {hc, vc} <= '0;
end

//------------------------------------------------------------------ IRQ and NMI
logic irq;
always_ff @(posedge clk) begin
    if (vc == 9'd240) irq <= hc < 9'd80;
    else              irq <= 1'b0;
    if (reset) irq <= 1'b0;
end

assign t65_0_i.res_n  = ~reset;
assign t65_0_i.enable = cpu_en;
assign t65_0_i.rdy    = 1'b1;
assign t65_0_i.irq_n  = ~irq;
assign t65_0_i.nmi_n  = ~coin;
assign t65_0_i.di     = di;

//------------------------------------------------------------------ tiles
wire       mirror = flip ^ crt_flip;
wire [7:0] fx     = mirror ? 8'd255 - hc[7:0] : hc[7:0];
wire [7:0] fy     = mirror ? 8'd255 - vc[7:0] : vc[7:0];
wire [9:0] tile_a = {5'd31 - fx[7:3], fy[7:3]};

// pixel pipeline inside the 8-clock slot: ph 0 video / colour RAM, ph 3 character RAM, ph 7 output
logic [7:0] code_q, col_q;
logic [2:0] px_bit, row_q;
always_ff @(posedge clk) begin
    if (ph == 3'd2) begin
        code_q <= pr_o[1].b_q;
        col_q  <= pr_o[2].b_q;
        px_bit <= 3'd7 - fx[2:0];
        row_q  <= fy[2:0];
    end
end

wire       pix = pr_o[3].b_q[px_bit];
wire [2:0] c   = col_q[2:0];

always_ff @(posedge clk) begin
    ce_pix <= ph == 3'd7;
    if (ph == 3'd7) begin
        video_r      <= {8{pix & ~c[2]}};
        video_g      <= {8{pix & ~c[1]}};
        video_b      <= {8{pix & ~c[0]}};
        video_hblank <= hc >= 9'd256;
        video_vblank <= vc < 9'd16 || vc >= 9'd240;
        video_hs     <= hc >= hs_at && hc < hs_at + 9'd32;
        video_vs     <= vc >= vs_at && vc < vs_at + 9'd3;
    end
end

//------------------------------------------------------------------ RAM pool
always_comb begin
    pr_i = '0;
    // block 0: scratch RAM, port B = hiscore
    pr_i[0].a_addr = {6'd0, a[9:0]};
    pr_i[0].a_d    = dw;
    pr_i[0].a_we   = wr_cyc && sel_ram;
    pr_i[0].b_addr = {6'd0, hs_address[9:0]};
    pr_i[0].b_d    = hs_data_in;
    pr_i[0].b_we   = hs_write;
    // blocks 1-3: CPU on port A, display on port B
    pr_i[1].a_addr = {6'd0, a[9:0]};
    pr_i[1].a_d    = dw;
    pr_i[1].a_we   = wr_cyc && sel_vram;
    pr_i[1].b_addr = {6'd0, tile_a};
    pr_i[2].a_addr = {6'd0, a[9:0]};
    pr_i[2].a_d    = dw;
    pr_i[2].a_we   = wr_cyc && sel_cram;
    pr_i[2].b_addr = {6'd0, tile_a};
    pr_i[3].a_addr = {5'd0, a[10:0]};
    pr_i[3].a_d    = dw;
    pr_i[3].a_we   = wr_cyc && sel_gram;
    pr_i[3].b_addr = {5'd0, code_q, row_q};
end
assign hs_data_out = pr_o[0].b_q;

// sound: the M-10 sound board circuits as stand-ins (dsnd_engine program); muted by A400 bit 3 while the cabinet's
// demo sounds are off
assign dsnd_0_i.src = {48'd0, a100, ctrl};
assign audio        = (!p_cab[1] && ctrl[3]) ? 16'sd0 : dsnd_0_o.out;

endmodule
