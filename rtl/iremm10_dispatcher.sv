//============================================================================
//  iremm10_dispatcher - IremM10 shared pools and board select
//  Copyright (C) 2026 Rodimus
//
//  variant 0 test card, 1 M10, 2 M11 (IPM Invader), 3 M11 (Andromeda / Sky Chuter), 4 M15,
//  5 M27 Red Alert, 6 M27 WW III, 7 M27 Panther, 8 M27 Demoneye-X.
//  Boards: m10 (variants 1-3), m15 (4), m27 (5-8).
//============================================================================

module iremm10_dispatcher
(
    input  logic        clk,
    input  logic        reset,
    input  logic        pause,
    input  logic  [7:0] variant,
    input  logic  [7:0] core_byte,
    input  logic  [7:0] game_flags2,
    output logic        ce_pix,

    input  logic [47:0] in_ports,
    input  logic  [7:0] lever,                  // Panther's gun-range lever (top level, 0x80 = rest)

    input  logic [24:0] ioctl_addr,
    input  logic  [7:0] ioctl_dout,
    input  logic        ioctl_wr0,
    input  logic        ioctl_wr1,              // game-ID block byte (clears the sound-program flag)
    input  logic        ioctl_wr5,              // sound board program byte (MRA index 5, sent after index 1)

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

    output logic signed [15:0] audio_l,
    output logic signed [15:0] audio_r,

    input  logic [15:0] hs_address,
    input  logic  [7:0] hs_data_in,
    output logic  [7:0] hs_data_out,
    input  logic        hs_write,
    input  logic        hs_access               // hiscore module reading / writing game RAM (CPU paused)
);

wire is_tc  = variant == 8'd0;
wire is_m10 = variant >= 8'd1 && variant <= 8'd3;
wire is_m15 = variant == 8'd4;
wire is_m27 = variant >= 8'd5 && variant <= 8'd8;

/////////////////////////////  Shared CPU / sound chip pool  /////////////////////////////

// t65_0: main CPU 6502. Users: m10 (M10, M11), m15 (M15), m27 (M27, every set)
chip_pool_pkg::t65_i_t t65_0_i;
chip_pool_pkg::t65_o_t t65_0_o, t65_0_w;
logic                  t65_0_sync;

t65sv_t65 t65_0 (.clk(clk), .i(t65_0_i), .o(t65_0_w), .sync(t65_0_sync));

assign t65_0_o.a    = t65_0_w.a;
assign t65_0_o.dout = t65_0_w.dout;
assign t65_0_o.rw   = t65_0_w.rw;
assign t65_0_o.sync = t65_0_sync;

// t65_1: sound CPU 6502 (M-37B sound board). Users: m27 (redalert, ww3, panther)
chip_pool_pkg::t65_i_t t65_1_i;
chip_pool_pkg::t65_o_t t65_1_o, t65_1_w;
logic                  t65_1_sync;

t65sv_t65 t65_1 (.clk(clk), .i(t65_1_i), .o(t65_1_w), .sync(t65_1_sync));

assign t65_1_o.a    = t65_1_w.a;
assign t65_1_o.dout = t65_1_w.dout;
assign t65_1_o.rw   = t65_1_w.rw;
assign t65_1_o.sync = t65_1_sync;

// z80pa85_0: 8085 voice CPU (UE-17B voice board, 8080 mode + RIM / SIM / SOD). Users: m27 (redalert)
chip_pool_pkg::z80pa85_i_t z80pa85_0_i;
chip_pool_pkg::z80pa85_o_t z80pa85_0_o;

t80sv_z80pa85 #(.MODE(0)) z80pa85_0 (.clk(clk), .reset_n(~(reset | z80pa85_0_i.rst)), .i(z80pa85_0_i), .o(z80pa85_0_o));

// m680x_0: MC6802 sound CPU (Demoneye-X prototype sound board). Users: m27 (demoneye)
chip_pool_pkg::m680x_i_t m680x_0_i;
chip_pool_pkg::m680x_o_t m680x_0_o;
logic [15:0] m680x_0_a;
logic  [7:0] m680x_0_dout;
logic        m680x_0_rw, m680x_0_vma, m680x_0_ba, m680x_0_e, m680x_0_q, m680x_0_xcs, m680x_0_os3;
logic [13:0] m680x_0_rom_a;
logic  [7:0] m680x_0_p1o, m680x_0_p1d, m680x_0_p3o, m680x_0_p3d, m680x_0_p4o, m680x_0_p4d;
logic  [4:0] m680x_0_p2o, m680x_0_p2d;

m6800sv #(.MODEL("MC6802")) m680x_0
(
    .clk(clk), .cen4(m680x_0_i.cen4), .reset_n(m680x_0_i.reset_n), .halt_n(m680x_0_i.halt_n), .mr(m680x_0_i.mr),
    .re(m680x_0_i.re), .irq_n(m680x_0_i.irq_n), .nmi_n(m680x_0_i.nmi_n), .d(m680x_0_i.d),
    .a(m680x_0_a), .dout(m680x_0_dout), .rw(m680x_0_rw), .vma(m680x_0_vma), .ba(m680x_0_ba), .e(m680x_0_e),
    .q(m680x_0_q), .x_cs(m680x_0_xcs),
    .rom_a(m680x_0_rom_a), .rom_d(m680x_0_i.rom_d),
    .p1_in(m680x_0_i.p1_in), .p2_in(m680x_0_i.p2_in[4:0]), .p3_in(m680x_0_i.p3_in), .p4_in(m680x_0_i.p4_in),
    .is3_n(m680x_0_i.is3_n),
    .p1_out(m680x_0_p1o), .p1_ddr(m680x_0_p1d), .p2_out(m680x_0_p2o), .p2_ddr(m680x_0_p2d),
    .p3_out(m680x_0_p3o), .p3_ddr(m680x_0_p3d), .p4_out(m680x_0_p4o), .p4_ddr(m680x_0_p4d),
    .os3_n(m680x_0_os3), .mode()
);

assign m680x_0_o.a      = m680x_0_a;
assign m680x_0_o.dout   = m680x_0_dout;
assign m680x_0_o.rw     = m680x_0_rw;
assign m680x_0_o.vma    = m680x_0_vma;
assign m680x_0_o.ba     = m680x_0_ba;
assign m680x_0_o.e      = m680x_0_e;
assign m680x_0_o.q      = m680x_0_q;
assign m680x_0_o.x_cs   = m680x_0_xcs;
assign m680x_0_o.os3_n  = m680x_0_os3;
assign m680x_0_o.rom_a  = m680x_0_rom_a;
assign m680x_0_o.p1_out = m680x_0_p1o;
assign m680x_0_o.p2_out = {3'd0, m680x_0_p2o};
assign m680x_0_o.p3_out = m680x_0_p3o;
assign m680x_0_o.p4_out = m680x_0_p4o;
assign m680x_0_o.p5_out = 8'd0;
assign m680x_0_o.p6_out = 8'd0;
assign m680x_0_o.p7_out = 8'd0;
assign m680x_0_o.p1_ddr = m680x_0_p1d;
assign m680x_0_o.p2_ddr = {3'd0, m680x_0_p2d};
assign m680x_0_o.p3_ddr = m680x_0_p3d;
assign m680x_0_o.p4_ddr = m680x_0_p4d;
assign m680x_0_o.p5_ddr = 8'd0;
assign m680x_0_o.p6_ddr = 8'd0;
assign m680x_0_o.p7_ddr = 8'd0;

// ay8910_0: AY-3-8910, port A read = the pins (ioa_in): both users read a sound command latch there.
// Users: m27 (redalert, ww3, panther: M-37B AY; demoneye: the AY with the sound latch on port A)
chip_pool_pkg::ay8910_i_t ay8910_0_i;
chip_pool_pkg::ay8910_o_t ay8910_0_o;

ay8910sv_fleet #(.TYPE(0), .PORTA_PINS(1'b1)) ay8910_0 (.clk(clk), .i(ay8910_0_i), .o(ay8910_0_o));

// ay8910_1: AY-3-8910, port reads = the registers. Users: m27 (demoneye: the AY with nothing on its ports)
chip_pool_pkg::ay8910_i_t ay8910_1_i;
chip_pool_pkg::ay8910_o_t ay8910_1_o;

ay8910sv_fleet #(.TYPE(0)) ay8910_1 (.clk(clk), .i(ay8910_1_i), .o(ay8910_1_o));

// hc55516_0: HC-55516 CVSD decoder (UE-17B voice board). Users: m27 (redalert)
chip_pool_pkg::hc55516_i_t hc55516_0_i;
chip_pool_pkg::hc55516_o_t hc55516_0_o;
logic signed [15:0] hc55516_0_out;

hc55516 hc55516_0 (.clk(clk), .rst(hc55516_0_i.rst), .cvsd_clk(hc55516_0_i.cvsd_clk), .digit(hc55516_0_i.digit), .out(hc55516_0_out));

assign hc55516_0_o.out = hc55516_0_out;

// pia6821_0: MC6821 PIA (Demoneye-X sound board). Users: m27 (demoneye)
chip_pool_pkg::pia6821_i_t pia6821_0_i;
chip_pool_pkg::pia6821_o_t pia6821_0_o;
logic [7:0] pia6821_0_dout, pia6821_0_pa_o, pia6821_0_pa_oe, pia6821_0_pb_o, pia6821_0_pb_oe;
logic       pia6821_0_irqa, pia6821_0_irqb, pia6821_0_ca2_o, pia6821_0_ca2_oe, pia6821_0_cb2_o, pia6821_0_cb2_oe;

pia6821 pia6821_0
(
    .clk(clk), .rst(pia6821_0_i.rst), .ce(pia6821_0_i.ce), .cs(pia6821_0_i.cs), .rw(pia6821_0_i.rw),
    .rs(pia6821_0_i.rs), .din(pia6821_0_i.din), .dout(pia6821_0_dout), .irqa(pia6821_0_irqa), .irqb(pia6821_0_irqb),
    .pa_i(pia6821_0_i.pa_i), .pa_pins(pia6821_0_i.pa_pins), .pa_o(pia6821_0_pa_o), .pa_oe(pia6821_0_pa_oe),
    .ca1(pia6821_0_i.ca1), .ca2_i(pia6821_0_i.ca2_i), .ca2_o(pia6821_0_ca2_o), .ca2_oe(pia6821_0_ca2_oe),
    .pb_i(pia6821_0_i.pb_i), .pb_o(pia6821_0_pb_o), .pb_oe(pia6821_0_pb_oe),
    .cb1(pia6821_0_i.cb1), .cb2_i(pia6821_0_i.cb2_i), .cb2_o(pia6821_0_cb2_o), .cb2_oe(pia6821_0_cb2_oe)
);

assign pia6821_0_o.dout   = pia6821_0_dout;
assign pia6821_0_o.irqa   = pia6821_0_irqa;
assign pia6821_0_o.irqb   = pia6821_0_irqb;
assign pia6821_0_o.pa_o   = pia6821_0_pa_o;
assign pia6821_0_o.pa_oe  = pia6821_0_pa_oe;
assign pia6821_0_o.ca2_o  = pia6821_0_ca2_o;
assign pia6821_0_o.ca2_oe = pia6821_0_ca2_oe;
assign pia6821_0_o.pb_o   = pia6821_0_pb_o;
assign pia6821_0_o.pb_oe  = pia6821_0_pb_oe;
assign pia6821_0_o.cb2_o  = pia6821_0_cb2_o;
assign pia6821_0_o.cb2_oe = pia6821_0_cb2_oe;

// dsnd_0: discrete sound engine, the board's circuits as a program from MRA index 5 (tools/dsnd_m10.py).
// Users: m10 (M10 sound board; M11 stand-in), m15 (stand-in), m27 (M-37B analog half; not Demoneye-X). TICK 1024 (the engine's maximum: 10-bit period
// counter): 48.83 kHz at 50 MHz, 45.82 kHz at 46.92 MHz
// (each set's program is assembled for its own rate). The output counts only once a program came with this MRA.
chip_pool_pkg::dsnd_i_t dsnd_0_i;
chip_pool_pkg::dsnd_o_t dsnd_0_o;
logic signed [15:0] dsnd_0_out, dsnd_0_out_r;
logic               dsnd_0_sample, dsnd_0_present;

dsnd_engine #(.TICK(1024)) dsnd_0
(
    .clk(clk), .reset(reset), .pause(pause),
    .prog_wr(ioctl_wr5), .prog_addr(ioctl_addr[12:0]), .prog_data(ioctl_dout),
    .src(dsnd_0_i.src), .out(dsnd_0_out), .out_r(dsnd_0_out_r), .sample(dsnd_0_sample)
);

always_ff @(posedge clk) begin
    if (ioctl_wr1) dsnd_0_present <= 1'b0;
    if (ioctl_wr5) dsnd_0_present <= 1'b1;
end

assign dsnd_0_o.out    = dsnd_0_present ? dsnd_0_out : 16'sd0;
assign dsnd_0_o.out_r  = dsnd_0_present ? dsnd_0_out_r : 16'sd0;
assign dsnd_0_o.sample = dsnd_0_sample;

// idle bus values: every reset asserted, every clock enable low
chip_pool_pkg::t65_i_t     t65_idle;
chip_pool_pkg::z80pa85_i_t z80pa85_idle;
chip_pool_pkg::m680x_i_t   m680x_idle;
chip_pool_pkg::ay8910_i_t  ay8910_idle;
chip_pool_pkg::hc55516_i_t hc55516_idle;
chip_pool_pkg::pia6821_i_t pia6821_idle;
chip_pool_pkg::dsnd_i_t    dsnd_idle;

always_comb begin
    t65_idle = '0;
    z80pa85_idle = '0;
    z80pa85_idle.rst = 1'b1;
    m680x_idle = '0;
    ay8910_idle = '0;
    ay8910_idle.rst = 1'b1;
    hc55516_idle = '0;
    hc55516_idle.rst = 1'b1;
    pia6821_idle = '0;
    pia6821_idle.rst = 1'b1;
    dsnd_idle = '0;
end

/////////////////////////////  Shared ROM blocks  /////////////////////////////

//   index 0 layout = tools/gen_mra.py REGIONS, the same for every set:
//   0x0000-0xBFFF  packed store, two read ports: rom0 = port B, rom1 = port A (ioctl address while a byte is written)
//                  maincpu 0x0000 +0x7000, audiocpu 0x7000 +0x2000, voice 0x7800 +0x4000, user1 0xB800 +0x0200
//                  bank 0 = 0x0000-0x7FFF (32K), bank 1 = 0x8000-0xBFFF (16K)
//   0xC000 +0x0200 proms (rom3, ROM_PARALLEL: M27 colour PROM read every pixel)
//   0xD000 +0x0800 tiles (rom2, ROM_PARALLEL: M10 / M11 character generator)
localparam int ROM_AW = 16;

logic [ROM_AW-1:0] rom0_a, rom1_a;
logic       [10:0] rom2_a;
logic        [8:0] rom3_a;
logic        [7:0] rom0_d, rom1_d, rom2_d, rom3_d;

logic [ROM_AW-1:0] rs_a;
logic  [7:0] rs0_qa, rs0_qb, rs1_qa, rs1_qb;
logic        rom0_b1, rom1_b1;

assign rs_a = ioctl_wr0 ? ioctl_addr[ROM_AW-1:0] : rom1_a;

dpram_dc #(.widthad_a(15)) rom_s0
(
    .clock_a(clk), .address_a(rs_a[14:0]), .data_a(ioctl_dout), .wren_a(ioctl_wr0 && ioctl_addr[24:15] == 10'd0),
    .q_a(rs0_qa),
    .clock_b(clk), .address_b(rom0_a[14:0]), .data_b(8'd0), .wren_b(1'b0),
    .q_b(rs0_qb)
);

dpram_dc #(.widthad_a(14)) rom_s1
(
    .clock_a(clk), .address_a(rs_a[13:0]), .data_a(ioctl_dout), .wren_a(ioctl_wr0 && ioctl_addr[24:14] == 11'd2),
    .q_a(rs1_qa),
    .clock_b(clk), .address_b(rom0_a[13:0]), .data_b(8'd0), .wren_b(1'b0),
    .q_b(rs1_qb)
);

always_ff @(posedge clk) begin
    rom0_b1 <= rom0_a[15];
    rom1_b1 <= rom1_a[15];
end

assign rom0_d = rom0_b1 ? rs1_qb : rs0_qb;
assign rom1_d = rom1_b1 ? rs1_qa : rs0_qa;

dpram_dc #(.widthad_a(9)) rom_proms
(
    .clock_a(clk), .address_a(ioctl_addr[8:0]), .data_a(ioctl_dout), .wren_a(ioctl_wr0 && ioctl_addr[24:9] == 16'h0060),
    .q_a(),
    .clock_b(clk), .address_b(rom3_a), .data_b(8'd0), .wren_b(1'b0),
    .q_b(rom3_d)
);

dpram_dc #(.widthad_a(11)) rom_tiles
(
    .clock_a(clk), .address_a(ioctl_addr[10:0]), .data_a(ioctl_dout), .wren_a(ioctl_wr0 && ioctl_addr[24:11] == 14'h001A),
    .q_a(),
    .clock_b(clk), .address_b(rom2_a), .data_b(8'd0), .wren_b(1'b0),
    .q_b(rom2_d)
);

/////////////////////////////  Shared RAM pool  /////////////////////////////

//   block  m10 (M10 / M11)       m15 (M15)            m27 (M27)                         size
//   0      scratch RAM 768       scratch RAM 768      work RAM 8K (port B = hiscore)    8K
//   1      video RAM 1K          video RAM 1K         bitmap video RAM 8K               8K
//   2      colour RAM 1K         colour RAM 1K        character RAM 4K (demoneye 8K)    8K
//   3      character gen RAM 1K  character gen 2K     bitmap colour RAM 1K (3 bit)      2K
//   4      -                     -                    sound CPU RAM 1K (M-37B)          1K
//   5      -                     -                    voice CPU RAM 1K (UE-17B)         1K
//   hiscore: port B of block 0 on every board
localparam int RAM_BLOCKS = 6;

ram_pool_pkg::pram_i_t [RAM_BLOCKS-1:0] pool_i;
ram_pool_pkg::pram_o_t [RAM_BLOCKS-1:0] pool_o;

function automatic int ram_aw(input int n);
    case (n)
        0, 1, 2: ram_aw = 13;
        3:       ram_aw = 11;
        default: ram_aw = 10;
    endcase
endfunction

genvar pn;
generate
    for (pn = 0; pn < RAM_BLOCKS; pn = pn + 1) begin : rpool
        localparam int AW = ram_aw(pn);
        dpram_dc #(.widthad_a(AW)) ram
        (
            .clock_a(clk), .address_a(pool_i[pn].a_addr[AW-1:0]), .data_a(pool_i[pn].a_d), .wren_a(pool_i[pn].a_we),
            .q_a(pool_o[pn].a_q),
            .clock_b(clk), .address_b(pool_i[pn].b_addr[AW-1:0]), .data_b(pool_i[pn].b_d), .wren_b(pool_i[pn].b_we),
            .q_b(pool_o[pn].b_q)
        );
    end
endgenerate

/////////////////////////////  Boards  /////////////////////////////

// test card (variant 0)
logic        tc_ce, tc_hs, tc_vs, tc_hb, tc_vb;
logic  [7:0] tc_r, tc_g, tc_b, tc_hs_d;
logic [11:0] tc_rom_a;
logic signed [15:0] tc_audio;
ram_pool_pkg::pram_i_t [0:0] tc_pr_i;

testcard_board testcard
(
    .clk(clk),
    .reset(reset | ~is_tc),
    .pause(pause),
    .ce_pix(tc_ce),
    .in_ports(in_ports),
    .rom_a(tc_rom_a),
    .rom_d(rom0_d),
    .crt_flip(crt_flip),
    .h_adj(h_adj),
    .v_adj(v_adj),
    .video_r(tc_r),
    .video_g(tc_g),
    .video_b(tc_b),
    .video_hs(tc_hs),
    .video_vs(tc_vs),
    .video_hblank(tc_hb),
    .video_vblank(tc_vb),
    .audio(tc_audio),
    .hs_address(hs_address),
    .hs_data_in(hs_data_in),
    .hs_data_out(tc_hs_d),
    .hs_write(hs_write),
    .pr_i(tc_pr_i),
    .pr_o(pool_o[0:0])
);

// board m10 (variants 1-3: M10, M11): t65_0, dsnd_0, rom0, rom2, RAM blocks 0-3
chip_pool_pkg::t65_i_t m10_t65_0_i;
chip_pool_pkg::dsnd_i_t m10_dsnd_0_i;
logic        m10_ce, m10_hs, m10_vs, m10_hb, m10_vb;
logic  [7:0] m10_r, m10_g, m10_b, m10_hs_d;
logic [15:0] m10_rom0_a;
logic [10:0] m10_rom2_a;
logic signed [15:0] m10_audio;
ram_pool_pkg::pram_i_t [RAM_BLOCKS-1:0] m10_pr_i;

m10_board m10
(
    .clk(clk),
    .reset(reset | ~is_m10),
    .pause(pause),
    .variant(variant),
    .ce_pix(m10_ce),
    .in_ports(in_ports),
    .t65_0_i(m10_t65_0_i),
    .t65_0_o(t65_0_o),
    .dsnd_0_i(m10_dsnd_0_i),
    .dsnd_0_o(dsnd_0_o),
    .rom0_a(m10_rom0_a),
    .rom0_d(rom0_d),
    .rom2_a(m10_rom2_a),
    .rom2_d(rom2_d),
    .crt_flip(crt_flip),
    .h_adj(h_adj),
    .v_adj(v_adj),
    .video_r(m10_r),
    .video_g(m10_g),
    .video_b(m10_b),
    .video_hs(m10_hs),
    .video_vs(m10_vs),
    .video_hblank(m10_hb),
    .video_vblank(m10_vb),
    .audio(m10_audio),
    .hs_address(hs_address),
    .hs_data_in(hs_data_in),
    .hs_data_out(m10_hs_d),
    .hs_write(hs_write),
    .hs_access(hs_access),
    .pr_i(m10_pr_i[3:0]),
    .pr_o(pool_o[3:0])
);
assign m10_pr_i[RAM_BLOCKS-1:4] = '0;

// board m15 (variant 4: M15): t65_0, dsnd_0, rom0, RAM blocks 0-3
chip_pool_pkg::t65_i_t m15_t65_0_i;
chip_pool_pkg::dsnd_i_t m15_dsnd_0_i;
logic        m15_ce, m15_hs, m15_vs, m15_hb, m15_vb;
logic  [7:0] m15_r, m15_g, m15_b, m15_hs_d;
logic [15:0] m15_rom0_a;
logic signed [15:0] m15_audio;
ram_pool_pkg::pram_i_t [RAM_BLOCKS-1:0] m15_pr_i;

m15_board m15
(
    .clk(clk),
    .reset(reset | ~is_m15),
    .pause(pause),
    .ce_pix(m15_ce),
    .in_ports(in_ports),
    .t65_0_i(m15_t65_0_i),
    .t65_0_o(t65_0_o),
    .dsnd_0_i(m15_dsnd_0_i),
    .dsnd_0_o(dsnd_0_o),
    .rom0_a(m15_rom0_a),
    .rom0_d(rom0_d),
    .crt_flip(crt_flip),
    .h_adj(h_adj),
    .v_adj(v_adj),
    .video_r(m15_r),
    .video_g(m15_g),
    .video_b(m15_b),
    .video_hs(m15_hs),
    .video_vs(m15_vs),
    .video_hblank(m15_hb),
    .video_vblank(m15_vb),
    .audio(m15_audio),
    .hs_address(hs_address),
    .hs_data_in(hs_data_in),
    .hs_data_out(m15_hs_d),
    .hs_write(hs_write),
    .pr_i(m15_pr_i[3:0]),
    .pr_o(pool_o[3:0])
);
assign m15_pr_i[RAM_BLOCKS-1:4] = '0;

// board m27 (variants 5-8: M27): t65_0, t65_1, z80pa85_0, m680x_0, ay8910_0, ay8910_1, hc55516_0, pia6821_0, dsnd_0,
// rom0, rom1, rom3, RAM blocks 0-5
chip_pool_pkg::t65_i_t     m27_t65_0_i, m27_t65_1_i;
chip_pool_pkg::z80pa85_i_t m27_z80pa85_0_i;
chip_pool_pkg::m680x_i_t   m27_m680x_0_i;
chip_pool_pkg::ay8910_i_t  m27_ay8910_0_i, m27_ay8910_1_i;
chip_pool_pkg::hc55516_i_t m27_hc55516_0_i;
chip_pool_pkg::pia6821_i_t m27_pia6821_0_i;
chip_pool_pkg::dsnd_i_t    m27_dsnd_0_i;
logic        m27_ce, m27_hs, m27_vs, m27_hb, m27_vb;
logic  [7:0] m27_r, m27_g, m27_b, m27_hs_d;
logic [15:0] m27_rom0_a, m27_rom1_a;
logic  [8:0] m27_rom3_a;
logic signed [15:0] m27_audio;
ram_pool_pkg::pram_i_t [RAM_BLOCKS-1:0] m27_pr_i;

m27_board m27
(
    .clk(clk),
    .reset(reset | ~is_m27),
    .pause(pause),
    .variant(variant),
    .ce_pix(m27_ce),
    .in_ports(in_ports),
    .lever(lever),
    .t65_0_i(m27_t65_0_i),
    .t65_0_o(t65_0_o),
    .t65_1_i(m27_t65_1_i),
    .t65_1_o(t65_1_o),
    .ay8910_0_i(m27_ay8910_0_i),
    .ay8910_0_o(ay8910_0_o),
    .z80pa85_0_i(m27_z80pa85_0_i),
    .z80pa85_0_o(z80pa85_0_o),
    .hc55516_0_i(m27_hc55516_0_i),
    .hc55516_0_o(hc55516_0_o),
    .m680x_0_i(m27_m680x_0_i),
    .m680x_0_o(m680x_0_o),
    .ay8910_1_i(m27_ay8910_1_i),
    .ay8910_1_o(ay8910_1_o),
    .pia6821_0_i(m27_pia6821_0_i),
    .pia6821_0_o(pia6821_0_o),
    .dsnd_0_i(m27_dsnd_0_i),
    .dsnd_0_o(dsnd_0_o),
    .rom0_a(m27_rom0_a),
    .rom0_d(rom0_d),
    .rom1_a(m27_rom1_a),
    .rom1_d(rom1_d),
    .rom3_a(m27_rom3_a),
    .rom3_d(rom3_d),
    .crt_flip(crt_flip),
    .h_adj(h_adj),
    .v_adj(v_adj),
    .video_r(m27_r),
    .video_g(m27_g),
    .video_b(m27_b),
    .video_hs(m27_hs),
    .video_vs(m27_vs),
    .video_hblank(m27_hb),
    .video_vblank(m27_vb),
    .audio(m27_audio),
    .hs_address(hs_address),
    .hs_data_in(hs_data_in),
    .hs_data_out(m27_hs_d),
    .hs_write(hs_write),
    .pr_i(m27_pr_i),
    .pr_o(pool_o)
);
// not built yet: Demoneye-X sound board (m680x_0, ay8910_1, pia6821_0)

// variant muxes: chip pool
assign t65_0_i     = is_m10 ? m10_t65_0_i : is_m15 ? m15_t65_0_i : is_m27 ? m27_t65_0_i : t65_idle;
assign t65_1_i     = is_m27 ? m27_t65_1_i     : t65_idle;
assign z80pa85_0_i = is_m27 ? m27_z80pa85_0_i : z80pa85_idle;
assign m680x_0_i   = is_m27 ? m27_m680x_0_i   : m680x_idle;
assign ay8910_0_i  = is_m27 ? m27_ay8910_0_i  : ay8910_idle;
assign ay8910_1_i  = is_m27 ? m27_ay8910_1_i  : ay8910_idle;
assign hc55516_0_i = is_m27 ? m27_hc55516_0_i : hc55516_idle;
assign pia6821_0_i = is_m27 ? m27_pia6821_0_i : pia6821_idle;
assign dsnd_0_i    = is_m10 ? m10_dsnd_0_i : is_m15 ? m15_dsnd_0_i : is_m27 ? m27_dsnd_0_i : dsnd_idle;

// variant muxes: ROM blocks
assign rom0_a = is_m10 ? m10_rom0_a : is_m15 ? m15_rom0_a : is_m27 ? m27_rom0_a : {4'd0, tc_rom_a};
assign rom1_a = is_m27 ? m27_rom1_a : '0;
assign rom2_a = is_m10 ? m10_rom2_a : '0;
assign rom3_a = is_m27 ? m27_rom3_a : '0;

// variant muxes: RAM pool
always_comb begin
    pool_i = '0;
    if (is_m10)      pool_i = m10_pr_i;
    else if (is_m15) pool_i = m15_pr_i;
    else if (is_m27) pool_i = m27_pr_i;
    else             pool_i[0] = tc_pr_i[0];
end

// variant muxes: video, audio, hiscore
assign ce_pix       = is_m10 ? m10_ce    : is_m15 ? m15_ce    : is_m27 ? m27_ce    : is_tc ? tc_ce    : 1'b0;
assign video_r      = is_m10 ? m10_r     : is_m15 ? m15_r     : is_m27 ? m27_r     : is_tc ? tc_r     : 8'd0;
assign video_g      = is_m10 ? m10_g     : is_m15 ? m15_g     : is_m27 ? m27_g     : is_tc ? tc_g     : 8'd0;
assign video_b      = is_m10 ? m10_b     : is_m15 ? m15_b     : is_m27 ? m27_b     : is_tc ? tc_b     : 8'd0;
assign video_hs     = is_m10 ? m10_hs    : is_m15 ? m15_hs    : is_m27 ? m27_hs    : is_tc ? tc_hs    : 1'b0;
assign video_vs     = is_m10 ? m10_vs    : is_m15 ? m15_vs    : is_m27 ? m27_vs    : is_tc ? tc_vs    : 1'b0;
assign video_hblank = is_m10 ? m10_hb    : is_m15 ? m15_hb    : is_m27 ? m27_hb    : is_tc ? tc_hb    : 1'b1;
assign video_vblank = is_m10 ? m10_vb    : is_m15 ? m15_vb    : is_m27 ? m27_vb    : is_tc ? tc_vb    : 1'b1;
assign audio_l      = is_m10 ? m10_audio : is_m15 ? m15_audio : is_m27 ? m27_audio : is_tc ? tc_audio : 16'sd0;
assign audio_r      = audio_l;
assign hs_data_out  = is_m10 ? m10_hs_d  : is_m15 ? m15_hs_d  : is_m27 ? m27_hs_d  : is_tc ? tc_hs_d  : 8'd0;

endmodule
