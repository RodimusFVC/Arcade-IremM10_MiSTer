//============================================================================
//  m10_board.sv - Irem M-10 / M-11 main board (IPM Invader, Andromeda SS, Sky Chuter)
//  Copyright (C) 2026 Rodimus
//
//  Variants: 1 M10 (ipminvad, ipminvad1; 12.5 MHz XTAL), 2 M11 with the IPM Invader strips (ipminvad2),
//  3 M11 with the Andromeda strips (andromed, skychut; 11.73 MHz XTAL). clk = 4 x XTAL (pll_switch set 0 / 1):
//  pixel = clk / 8, 6502 = clk / 64. No schematics on file.
//  Based on MAME irem/m10.cpp (Lee Taylor, Couriersud, BSD-3-Clause)
//
//  Pools: t65_0 = main 6502, dsnd_0 = sound engine; rom0 = program (CPU 0x1000-0x2FFF -> 0x0000, 0xFC00-0xFFFF -> 0x0C00); rom2 = tile
//  character ROM (2K); RAM block 0 = scratch RAM 0x0000-0x02FF (port B = hiscore), block 1 = video RAM 0x4000 (port B = hiscore while it
//  accesses video RAM),
//  block 2 = colour RAM 0x4800, block 3 = background strip RAM 0x5000 (ports B = display).
//
//  Video (unrotated raster, x 0-255 / y 0-255 as counted below): 32 x 32 tiles of 8 x 8, video RAM index (31 - x / 8) * 32 + y / 8,
//  colour RAM bits 2:0, pen 0 transparent. Behind them four 8 x 256 background strips from the strip RAM (strip i =
//  bytes i * 256 + y) at per-game x positions and colours (IPM Invader / Andromeda sets), and the "bottom line"
//  (x = 16, white) while A400 bit 5 is low. Colour c lights R = !c[2], G = !c[1], B = !c[0]. Flip (A400 bit 4 low,
//  cocktail only) and CRT Flip mirror the whole raster: every layer is read at (255 - x, 255 - y).
//
//  IRQ: 74123 astable (16K, 2.2 uF: 9.185 ms) triggering a second 74123 (1K, 1 uF: 0.425 ms) on IRQ; a read of A700
//  clears it. The astable starts at reset (first IRQ at time 0). Coin = NMI.
//
//  Sound: dsnd_0 runs the board's circuits from the MRA's index-5 program (tools/dsnd_m10.py); sources 0 = A400, 1 = A100,
//  2 bit 0 = flips on every A400 write (each write fires the selected sound).
//  M10 = the M-10 sound board schematic (IPM Invader manual). M11 sets (ipminvad2, andromed, skychut): original sound
//  source unavailable (no M-11S schematic, no recordings); the M-10 circuits stand in.
//
//  Redistribution and use in source and synthesized forms, with or without modification, are permitted
//  provided that the above copyright notice is retained. THIS SOFTWARE IS PROVIDED "AS IS" WITHOUT WARRANTY.
//============================================================================

module m10_board
(
    input  logic        clk,
    input  logic        reset,
    input  logic        pause,
    input  logic  [7:0] variant,
    output logic        ce_pix,

    input  logic [47:0] in_ports,

    output chip_pool_pkg::t65_i_t     t65_0_i,
    input  chip_pool_pkg::t65_o_t     t65_0_o,
    output chip_pool_pkg::dsnd_i_t    dsnd_0_i,
    input  chip_pool_pkg::dsnd_o_t    dsnd_0_o,

    output logic [15:0] rom0_a,
    input  logic  [7:0] rom0_d,
    output logic [10:0] rom2_a,
    input  logic  [7:0] rom2_d,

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
    input  logic        hs_access,             // the hiscore module is reading / writing (CPU paused)

    output ram_pool_pkg::pram_i_t [3:0] pr_i,
    input  ram_pool_pkg::pram_o_t [3:0] pr_o
);

wire m11      = variant != 8'd1;               // M-11 raster and clock set
wire andromed = variant == 8'd3;               // Andromeda / Sky Chuter strip positions and colours

wire  [7:0] p_in  = in_ports[7:0];             // INPUTS (A300)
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
wire sel_rom  = a[15:12] == 4'h1 || a[15:12] == 4'h2;       // 1000-2FFF
wire sel_vec  = a[15:10] == 6'b111111;                      // FC00-FFFF = 1C00-1FFF
wire sel_vram = a[15:10] == 6'b010000;                      // 4000-43FF
wire hs_vram  = hs_address[15:10] == 6'b010000;             // hiscore range in video RAM (Sky Chuter 406D)
wire sel_cram = a[15:10] == 6'b010010;                      // 4800-4BFF
wire sel_bram = a[15:10] == 6'b010100;                      // 5000-53FF
wire sel_dsw  = a == 16'hA200;
wire sel_in   = a == 16'hA300;
wire sel_ctrl = a == 16'hA400;
wire sel_clr  = a == 16'hA700;
wire sel_a100 = a == 16'hA100;                              // M11 sound latch

assign rom0_a = sel_vec ? {4'd0, 2'b11, a[9:0]} : a - 16'h1000;

// one write / IRQ clear per CPU cycle, at the enable (the T65 still holds this cycle's address and data)
wire wr_cyc = cpu_en && !rd;

logic [7:0] di;
always_ff @(posedge clk) begin
    di <= sel_ram             ? pr_o[0].a_q :
          (sel_rom | sel_vec) ? rom0_d      :
          sel_vram            ? pr_o[1].a_q :
          sel_cram            ? pr_o[2].a_q :
          sel_bram            ? pr_o[3].a_q :
          sel_dsw             ? p_dsw       :
          sel_in              ? p_in        : 8'h00;     // A700 and unmapped addresses read 0
end

// A400: bit 5 low = bottom line, bit 4 low = flip (cocktail cabinet only); bit 7 = demo mode (polarity per board, see audio); M10: bits 3:0 = sound.
// A100 (M11): sound bits. Both latches go to the sound program (dsnd_0 sources 0 / 1).
logic       bottomline, flip;
logic [7:0] ctrl, a100;
logic       a400_tog;                          // flips on every A400 write: the sound decoder fires per write
always_ff @(posedge clk) begin
    if (wr_cyc && sel_ctrl) begin
        ctrl       <= dw;
        a400_tog   <= ~a400_tog;
        bottomline <= ~dw[5];
        if (p_cab[0]) flip <= ~dw[4];
    end
    if (wr_cyc && sel_a100 && m11) a100 <= dw;
    if (reset) begin
        ctrl       <= 8'hFF;
        a400_tog   <= 1'b0;
        a100       <= 8'h00;
        bottomline <= 1'b0;
        flip       <= 1'b0;
    end
end

//------------------------------------------------------------------ IRQ (74123 pair) and NMI
wire [18:0] osc_period = m11 ? 19'd430960 : 19'd459250;    // 9.185 ms at 46.92 / 50 MHz
wire [14:0] irq_width  = m11 ? 15'd19941  : 15'd21250;     // 0.425 ms
logic [18:0] osc;
logic [14:0] irq_cnt;
logic        irq;

always_ff @(posedge clk) begin
    if (!pause) begin
        osc <= osc == osc_period - 19'd1 ? 19'd0 : osc + 19'd1;
        if (osc == 19'd0) begin
            irq     <= 1'b1;
            irq_cnt <= irq_width;
        end else if (irq_cnt != 15'd0) begin
            irq_cnt <= irq_cnt - 15'd1;
            if (irq_cnt == 15'd1) irq <= 1'b0;
        end
    end
    if (cpu_en && rd && sel_clr) begin
        irq     <= 1'b0;
        irq_cnt <= 15'd0;
    end
    if (reset) begin
        osc     <= 19'd0;
        irq     <= 1'b0;
        irq_cnt <= 15'd0;
    end
end

assign t65_0_i.res_n  = ~reset;
assign t65_0_i.enable = cpu_en;
assign t65_0_i.rdy    = 1'b1;
assign t65_0_i.irq_n  = ~irq;
assign t65_0_i.nmi_n  = ~coin;
assign t65_0_i.di     = di;

//------------------------------------------------------------------ raster
// M10: 360 x 281, visible x 8-247, y 16-239. M11: 372 x 262, visible x 0-255, y 16-239.
logic [8:0] hc, vc;
wire  [8:0] h_last  = m11 ? 9'd371 : 9'd359;
wire  [8:0] v_last  = m11 ? 9'd261 : 9'd280;
wire  [8:0] hb_from = m11 ? 9'd256 : 9'd248;
wire  [8:0] hb_to   = m11 ? 9'd0   : 9'd8;
wire  [8:0] hs_at   = (m11 ? 9'd300 : 9'd292) + {{5{h_adj[3]}}, h_adj};
wire  [8:0] vs_at   = (m11 ? 9'd246 : 9'd252) + {{5{v_adj[3]}}, v_adj};

always_ff @(posedge clk) begin
    if (ph == 3'd7) begin
        hc <= hc == h_last ? 9'd0 : hc + 9'd1;
        if (hc == h_last) vc <= vc == v_last ? 9'd0 : vc + 9'd1;
    end
    if (reset) {hc, vc} <= '0;
end

// every layer is read at the mirrored position while flipped
wire       mirror = flip ^ crt_flip;
wire [7:0] fx     = mirror ? 8'd255 - hc[7:0] : hc[7:0];
wire [7:0] fy     = mirror ? 8'd255 - vc[7:0] : vc[7:0];

// background strips: x positions / colours of the IPM Invader sets (variants 1, 2) and the Andromeda sets (3)
function automatic [7:0] strip_x(input logic [1:0] i, input logic andr);
    case (i)
    2'd0: strip_x = 8'd32;
    2'd1: strip_x = 8'd208;
    2'd2: strip_x = andr ? 8'd16 : 8'd56;
    2'd3: strip_x = andr ? 8'd24 : 8'd48;
    endcase
endfunction
function automatic [2:0] strip_c(input logic [1:0] i, input logic andr);
    case (i)
    2'd0: strip_c = 3'd3;
    2'd1: strip_c = andr ? 3'd0 : 3'd3;
    2'd2: strip_c = andr ? 3'd3 : 3'd5;
    2'd3: strip_c = andr ? 3'd3 : 3'd5;
    endcase
endfunction

logic       s_hit;
logic [1:0] s_idx;
logic [2:0] s_col;
always_comb begin
    s_hit = 1'b0;
    s_idx = 2'd0;
    for (int i = 3; i >= 0; i--)
        if (fx >= strip_x(2'(i), andromed) && fx <= strip_x(2'(i), andromed) + 8'd7) begin
            s_hit = 1'b1;
            s_idx = 2'(i);
        end
    s_col = strip_c(s_idx, andromed);
end

// pixel pipeline inside the 8-clock slot: ph 0 RAM addresses, ph 2 character ROM address, ph 7 output
wire [9:0] tile_a = {5'd31 - fx[7:3], fy[7:3]};
logic [7:0] code_q, col_q, strip_q;
logic       s_hit_q, line_q;
logic [2:0] s_col_q, px_bit;          // strip x positions are multiples of 8: one bit index for both layers

always_ff @(posedge clk) begin
    if (ph == 3'd2) begin
        code_q  <= pr_o[1].b_q;
        col_q   <= pr_o[2].b_q;
        strip_q <= pr_o[3].b_q;
        s_hit_q <= s_hit;
        s_col_q <= s_col;
        px_bit  <= 3'd7 - fx[2:0];
        line_q  <= bottomline && fx == 8'd16;
    end
end
assign rom2_a = {code_q, fy[2:0]};

logic [2:0] pen;
logic       lit;
always_comb begin
    lit = 1'b1;
    if (rom2_d[px_bit])                  pen = col_q[2:0];
    else if (line_q)                     pen = 3'd0;          // pen 1 = white
    else if (s_hit_q && strip_q[px_bit]) pen = s_col_q;
    else begin
        pen = 3'd0;
        lit = 1'b0;
    end
end

always_ff @(posedge clk) begin
    ce_pix <= ph == 3'd7;
    if (ph == 3'd7) begin
        video_r      <= {8{lit & ~pen[2]}};
        video_g      <= {8{lit & ~pen[1]}};
        video_b      <= {8{lit & ~pen[0]}};
        video_hblank <= m11 ? hc >= hb_from : (hc < hb_to || hc >= hb_from);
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
    pr_i[0].b_we   = hs_write && !hs_vram;
    // blocks 1-3: CPU on port A, display on port B (block 1: the hiscore port while it reads / writes video RAM)
    pr_i[1].a_addr = {6'd0, a[9:0]};
    pr_i[1].a_d    = dw;
    pr_i[1].a_we   = wr_cyc && sel_vram;
    pr_i[1].b_addr = (hs_access && hs_vram) ? {6'd0, hs_address[9:0]} : {6'd0, tile_a};
    pr_i[1].b_d    = hs_data_in;
    pr_i[1].b_we   = hs_write && hs_vram;
    pr_i[2].a_addr = {6'd0, a[9:0]};
    pr_i[2].a_d    = dw;
    pr_i[2].a_we   = wr_cyc && sel_cram;
    pr_i[2].b_addr = {6'd0, tile_a};
    pr_i[3].a_addr = {6'd0, a[9:0]};
    pr_i[3].a_d    = dw;
    pr_i[3].a_we   = wr_cyc && sel_bram;
    pr_i[3].b_addr = {6'd0, s_idx, fy};
end
assign hs_data_out = hs_vram ? pr_o[1].b_q : pr_o[0].b_q;

// sound: the M-10 sound board as a dsnd_engine program (M11: the same circuits as stand-ins); muted in demo mode
// (A400 bit 7) while the cabinet's demo sounds are off
assign dsnd_0_i.src = {40'd0, 7'd0, a400_tog, a100, ctrl};
// demo mode (attract): M10 writes bit 7 high (98 / B8 attract, 19 / 1D play), M11 low (7C-7F attract, DF play)
wire   demo         = m11 ? !ctrl[7] : ctrl[7];
assign audio        = (!p_cab[1] && demo) ? 16'sd0 : dsnd_0_o.out;

endmodule
