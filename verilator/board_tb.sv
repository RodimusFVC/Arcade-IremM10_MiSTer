//============================================================================
//  board_tb.sv - the real rtl/iremm10_dispatcher.sv driven from C++ (common/mister_sim.h).
//============================================================================
`default_nettype none

module board_tb
(
    input  wire        clk,
    input  wire        reset,
    input  wire  [7:0] in0, in1, in2, in3, in4, in5,
    input  wire        crt_flip,
    input  wire  [7:0] variant,
    input  wire  [7:0] core_byte,
    input  wire  [7:0] flags2,

    input  wire [24:0] ioctl_addr,
    input  wire  [7:0] ioctl_dout,
    input  wire        ioctl_wr0,              // the harness's write strobe for every download
    input  wire  [7:0] ioctl_index,            // which MRA index is being sent (set_index in sim_board.cpp)

    output wire  [7:0] video_r, video_g, video_b,
    output wire        video_hblank, video_vblank,
    output wire        ce_pix,
    output wire        video_hs, video_vs,
    output wire signed [15:0] audio,
    output wire signed [15:0] audio_r,

    output wire [15:0] cpu_addr,
    output wire        cpu_m1
);

    assign cpu_addr = 16'd0;
    assign cpu_m1   = 1'b0;

    iremm10_dispatcher dut
    (
        .clk(clk), .reset(reset), .pause(1'b0), .variant(variant), .core_byte(core_byte), .game_flags2(flags2), .ce_pix(ce_pix),
        .in_ports({in5, in4, in3, in2, in1, in0}), .lever(8'h80),
        .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout),
        .ioctl_wr0(ioctl_wr0 && ioctl_index == 8'd0), .ioctl_wr1(ioctl_wr0 && ioctl_index == 8'd1),
        .ioctl_wr5(ioctl_wr0 && ioctl_index == 8'd5),
        .crt_flip(crt_flip), .h_adj(4'd0), .v_adj(4'd0),
        .video_r(video_r), .video_g(video_g), .video_b(video_b),
        .video_hs(video_hs), .video_vs(video_vs), .video_hblank(video_hblank), .video_vblank(video_vblank),
        .audio_l(audio), .audio_r(audio_r),
        .hs_address(16'd0), .hs_data_in(8'd0), .hs_data_out(), .hs_write(1'b0), .hs_access(1'b0)
    );

endmodule
`default_nettype wire
