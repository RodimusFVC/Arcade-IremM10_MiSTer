//============================================================================
//  board_template.sv - IremM10 board template (NOT in files.qip, never compiled).
//  Copyright (C) 2026 Rodimus
//
//  Boards never instantiate a CPU, sound chip, ROM store or board RAM. Drive the pool ports. Copy this file to start a board.
//  Pools: rtl/iremm10_dispatcher.sv (chip_pool_pkg slots, Shared ROM blocks, Shared RAM pool rpool).
//  Boards go in rtl/boards/<board>/; replace the board's tie-off in the dispatcher.
//  Keep only the pool ports the board uses (the dispatcher's board section lists them per board).
//  Pool slots: t65_0 main 6502, t65_1 sound 6502, z80pa85_0 8085 voice, m680x_0 MC6802 sound,
//  ay8910_0 / ay8910_1 AY-3-8910, hc55516_0 CVSD, pia6821_0 PIA.
//  ROM: rom0 / rom1 = packed store (ports B / A), rom2 = tiles (M10 / M11), rom3 = colour PROM (M27).
//  RAM: pr_i / pr_o [5:0] = RAM pool blocks 0-5 (block map in the dispatcher); hiscore = port B of block 0.
//  CRT Flip is mandatory: crt_flip mirrors the picture 180 degrees inside the board (HDMI follows).
//============================================================================

module board_template
(
    input  logic        clk,
    input  logic        reset,
    input  logic        pause,
    input  logic  [7:0] variant,
    output logic        ce_pix,

    input  logic [47:0] in_ports,

    output chip_pool_pkg::t65_i_t     t65_0_i,
    input  chip_pool_pkg::t65_o_t     t65_0_o,
    output chip_pool_pkg::t65_i_t     t65_1_i,
    input  chip_pool_pkg::t65_o_t     t65_1_o,
    output chip_pool_pkg::z80pa85_i_t z80pa85_0_i,
    input  chip_pool_pkg::z80pa85_o_t z80pa85_0_o,
    output chip_pool_pkg::m680x_i_t   m680x_0_i,
    input  chip_pool_pkg::m680x_o_t   m680x_0_o,
    output chip_pool_pkg::ay8910_i_t  ay8910_0_i,
    input  chip_pool_pkg::ay8910_o_t  ay8910_0_o,
    output chip_pool_pkg::ay8910_i_t  ay8910_1_i,
    input  chip_pool_pkg::ay8910_o_t  ay8910_1_o,
    output chip_pool_pkg::hc55516_i_t hc55516_0_i,
    input  chip_pool_pkg::hc55516_o_t hc55516_0_o,
    output chip_pool_pkg::pia6821_i_t pia6821_0_i,
    input  chip_pool_pkg::pia6821_o_t pia6821_0_o,

    output logic [15:0] rom0_a,
    input  logic  [7:0] rom0_d,
    output logic [15:0] rom1_a,
    input  logic  [7:0] rom1_d,
    output logic [10:0] rom2_a,
    input  logic  [7:0] rom2_d,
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

assign ce_pix       = 1'b0;
assign t65_0_i      = '0;
assign t65_1_i      = '0;
assign z80pa85_0_i  = '0;
assign m680x_0_i    = '0;
assign ay8910_0_i   = '0;
assign ay8910_1_i   = '0;
assign hc55516_0_i  = '0;
assign pia6821_0_i  = '0;
assign rom0_a       = '0;
assign rom1_a       = '0;
assign rom2_a       = '0;
assign rom3_a       = '0;
assign video_r      = 8'd0;
assign video_g      = 8'd0;
assign video_b      = 8'd0;
assign video_hs     = 1'b0;
assign video_vs     = 1'b0;
assign video_hblank = 1'b1;
assign video_vblank = 1'b1;
assign audio        = 16'sd0;
assign hs_data_out  = 8'd0;
assign pr_i         = '0;

endmodule
