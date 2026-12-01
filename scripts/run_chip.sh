#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"
mkdir -p rtl tb

cat << 'VEOF' > rtl/next_best_chip_top.v
`timescale 1ns/1ps
module nb_bus_buf #(parameter WIDTH=1)(input wire [WIDTH-1:0] in_sig, output wire [WIDTH-1:0] out_sig);
  (* keep="true" *) wire [WIDTH-1:0] mid;
  assign #0.05 mid = in_sig;
  assign #0.05 out_sig = mid;
endmodule

module next_best_chip_top #(
  parameter GRID_X=10, parameter GRID_Y=10, parameter DATA_W=512,
  parameter ADDR_W=64, parameter RING_W=64, parameter HBM_SLICE_W=4
)(
  input wire clk, rst_n, wb_cyc_i, wb_stb_i, wb_we_i, ext_in_valid, ext_we_in,
  input wire central_in_valid, hold_en, bounce_trig,
  input wire [3:0] op_sel,
  input wire [31:0] wb_adr_i, wb_dat_i,
  input wire [ADDR_W-1:0] ext_addr_in,
  input wire [63:0] central_hbm_in,
  input wire [RING_W-1:0] ring_pulse_in,
  input wire [DATA_W-1:0] ext_data_in,
  output wire [31:0] wb_dat_o, mac_wave_acc_out,
  output wire [63:0] central_hbm_out,
  output wire [RING_W-1:0] ring_pulse_out,
  output wire [15:0] quad_core_out,
  output wire [DATA_W-1:0] ext_data_out,
  output wire wb_ack_o, ext_ack_out, state_hold_active, state_bounce_active,
  output wire phoenix_valid_out, ring_saturated, mac_wave_valid_out
);
  wire sys_clk, sys_rst_n;
  nb_bus_buf #(.WIDTH(1)) u_clk(.in_sig(clk), .out_sig(sys_clk));
  nb_bus_buf #(.WIDTH(1)) u_rst(.in_sig(rst_n), .out_sig(sys_rst_n));

  wire [31:0] csr_ctrl, csr_fp32;
  wire [15:0] csr_a16, csr_b16;
  wb_b4_csr_interconnect u_wb(
    .clk(sys_clk), .rst_n(sys_rst_n), .wb_cyc_i(wb_cyc_i), .wb_stb_i(wb_stb_i),
    .wb_we_i(wb_we_i), .wb_adr_i(wb_adr_i), .wb_dat_i(wb_dat_i),
    .wb_dat_o(wb_dat_o), .wb_ack_o(wb_ack_o),
    .csr_ctrl_o(csr_ctrl), .fp16_a_o(csr_a16), .fp16_b_o(csr_b16), .fp32_c_o(csr_fp32)
  );

  wire [ADDR_W-1:0] a0, a1, aa;
  wire [DATA_W-1:0] d0, d1, ad, cr, st;
  wire w0, w1, aw, ca;
  hertzbeat_core u_c0(.clk(sys_clk), .rst_n(sys_rst_n), .addr_out(a0), .wdata_out(d0), .we_out(w0));
  hertzbeat_core u_c1(.clk(sys_clk), .rst_n(sys_rst_n), .addr_out(a1), .wdata_out(d1), .we_out(w1));
  noc_router u_arb(
    .clk(sys_clk), .rst_n(sys_rst_n),
    .c0_addr(a0), .c0_wdata(d0), .c0_we(w0),
    .c1_addr(a1), .c1_wdata(d1), .c1_we(w1),
    .routed_addr(aa), .routed_data(ad), .routed_we(aw)
  );

  wire [ADDR_W-1:0] ma = ext_in_valid ? ext_addr_in : aa;
  wire [DATA_W-1:0] mw = ext_in_valid ? ext_data_in : ad;
  wire mwe = ext_in_valid ? ext_we_in : aw;

  cache_bank_64 u_cm(
    .clk(sys_clk), .rst_n(sys_rst_n), .addr_in(ma), .data_in(mw),
    .we_in(mwe), .data_out(cr), .ack(ca)
  );

  wire [63:0] fd;
  wire ff, fe;
  phoenix_fifo #(.WIDTH(64), .DEPTH(4)) u_pf(
    .clk(sys_clk), .rst(~sys_rst_n), .push(central_in_valid), .din(central_hbm_in),
    .full(ff), .pop(~fe), .dout(fd), .empty(fe)
  );

  phoenix_hbm_omni_4bit u_po(
    .clk(sys_clk), .rst_n(sys_rst_n), .central_in_valid(central_in_valid | ~fe),
    .hold_en(hold_en), .bounce_trig(bounce_trig), .op_sel(op_sel),
    .central_hbm_in(fe ? central_hbm_in : fd),
    .central_hbm_out(central_hbm_out), .quad_core_out(quad_core_out),
    .state_hold_active(state_hold_active), .state_bounce_active(state_bounce_active),
    .valid_out(phoenix_valid_out), .ring_saturated(ring_saturated)
  );

  phoenix_512bit_supertower u_ps(
    .clk(sys_clk), .rst_n(sys_rst_n), .in_valid(ext_in_valid | ca),
    .data_in(mw ^ cr), .hbm_slice(central_hbm_out[HBM_SLICE_W-1:0]),
    .data_out(st)
  );

  heartbeat_64bit_radial_ring u_rr(
    .clk(sys_clk), .rst_n(sys_rst_n),
    .pulse_in(ring_pulse_in ^ central_hbm_out), .pulse_out(ring_pulse_out)
  );

  localparam N = GRID_X * GRID_Y;
  wire [31:0] ta [0:N-1];
  wire tv [0:N-1];
  wire [15:0] nx [0:N-1], ny [0:N-1];

  genvar gx, gy;
  generate
    for (gy = 0; gy < GRID_Y; gy = gy + 1) begin : r
      for (gx = 0; gx < GRID_X; gx = gx + 1) begin : c
        localparam integer I = gy * GRID_X + gx;
        wire [15:0] al = (I == 0) ? ((csr_a16 != 16'h0) ? csr_a16 : mw[15:0]) : ta[I-1][15:0];
        wire [15:0] bl = (I == 0) ? ((csr_b16 != 16'h0) ? csr_b16 : mw[31:16]) : ring_pulse_out[15:0];
        wire [31:0] cl = (I == 0) ? ((csr_fp32 != 32'h0) ? csr_fp32 : {16'h0, quad_core_out}) : ta[I-1];
        wire vi = (I == 0) ? (ext_in_valid | phoenix_valid_out | csr_ctrl[0]) : tv[I-1];
        hertzbeat_fp16_mac_unit u_m(
          .clk(sys_clk), .rst_n(sys_rst_n), .in_valid(vi),
          .a_fp16(al), .b_fp16(bl), .c_fp32(cl),
          .result_fp32(ta[I]), .result_valid(tv[I])
        );
        noc_router_node #(.NODE_X(gx), .NODE_Y(gy)) u_n(
          .clk(sys_clk), .rst_n(sys_rst_n), .flit_in(ta[I][15:0]),
          .flit_out(nx[I]), .route_id(ny[I])
        );
      end
    end
  endgenerate

  nb_bus_buf #(.WIDTH(DATA_W)) u_bo(.in_sig(st ^ cr ^ {8{ring_pulse_out}}), .out_sig(ext_data_out));
  nb_bus_buf #(.WIDTH(32)) u_bw(.in_sig(ta[N-1] ^ {16'h0, nx[N-1]}), .out_sig(mac_wave_acc_out));
  assign ext_ack_out = ca | phoenix_valid_out;
  assign mac_wave_valid_out = tv[N-1];
endmodule
VEOF

cat << 'VEOF' > tb/tb_next_best_chip.v
`timescale 1ns/1ps
module tb_next_best_chip;
  reg clk, rst_n, wb_cyc_i, wb_stb_i, wb_we_i, ext_in_valid, ext_we_in, central_in_valid, hold_en, bounce_trig;
  reg [3:0] op_sel;
  reg [31:0] wb_adr_i, wb_dat_i;
  reg [63:0] ext_addr_in, central_hbm_in, ring_pulse_in;
  reg [511:0] ext_data_in;
  wire [31:0] wb_dat_o, mac_wave_acc_out;
  wire [63:0] central_hbm_out, ring_pulse_out;
  wire [15:0] quad_core_out;
  wire [511:0] ext_data_out;
  wire wb_ack_o, ext_ack_out, state_hold_active, state_bounce_active, phoenix_valid_out, ring_saturated, mac_wave_valid_out;
  integer p = 0, f = 0;

  next_best_chip_top uut(
    .clk(clk), .rst_n(rst_n), .wb_cyc_i(wb_cyc_i), .wb_stb_i(wb_stb_i), .wb_we_i(wb_we_i),
    .wb_adr_i(wb_adr_i), .wb_dat_i(wb_dat_i), .wb_dat_o(wb_dat_o), .wb_ack_o(wb_ack_o),
    .ext_in_valid(ext_in_valid), .ext_we_in(ext_we_in), .ext_addr_in(ext_addr_in), .ext_data_in(ext_data_in),
    .ext_data_out(ext_data_out), .ext_ack_out(ext_ack_out), .central_in_valid(central_in_valid),
    .hold_en(hold_en), .bounce_trig(bounce_trig), .op_sel(op_sel), .central_hbm_in(central_hbm_in),
    .central_hbm_out(central_hbm_out), .quad_core_out(quad_core_out), .state_hold_active(state_hold_active),
    .state_bounce_active(state_bounce_active), .phoenix_valid_out(phoenix_valid_out),
    .ring_saturated(ring_saturated), .ring_pulse_in(ring_pulse_in), .ring_pulse_out(ring_pulse_out),
    .mac_wave_acc_out(mac_wave_acc_out), .mac_wave_valid_out(mac_wave_valid_out)
  );

  always #5 clk = ~clk;
  initial begin
    clk = 0; rst_n = 0; wb_cyc_i = 0; wb_stb_i = 0; wb_we_i = 0;
    wb_adr_i = 0; wb_dat_i = 0; ext_in_valid = 0; ext_we_in = 0;
    ext_addr_in = 0; ext_data_in = 0; central_in_valid = 0;
    hold_en = 0; bounce_trig = 0; op_sel = 4'h1;
    central_hbm_in = 64'hFEDCBA9876543210;
    ring_pulse_in = 64'h8000000000000001;
    #25 rst_n = 1;
    @(posedge clk) begin
      wb_cyc_i <= 1; wb_stb_i <= 1; wb_we_i <= 1;
      wb_adr_i <= 32'h4; wb_dat_i <= {16'h3C00, 16'h4000};
      ext_in_valid <= 1; ext_we_in <= 1;
      ext_addr_in <= 64'h1240; ext_data_in <= {16{32'hA5A55A5A}};
      central_in_valid <= 1;
    end
    @(posedge clk) begin
      wb_cyc_i <= 0; wb_stb_i <= 0; wb_we_i <= 0;
      ext_in_valid <= 0; ext_we_in <= 0; central_in_valid <= 0;
    end
    repeat (24) begin
      @(posedge clk);
      ring_pulse_in <= {ring_pulse_in[62:0], ring_pulse_in[63]};
      $display("t=%0t ring=%h hbm=%h mac=%h v=%b", $time, ring_pulse_out, central_hbm_out, mac_wave_acc_out, mac_wave_valid_out);
    end
    @(posedge clk) hold_en <= 1;
    repeat (3) @(posedge clk);
    if (state_hold_active === 1'b1) begin $display("[PASS] Hold"); p = p + 1; end else begin $display("[FAIL] Hold"); f = f + 1; end
    @(posedge clk) begin hold_en <= 0; bounce_trig <= 1; end
    @(posedge clk) bounce_trig <= 0;
    repeat (4) @(posedge clk);
    if (mac_wave_valid_out === 1'b1) begin $display("[PASS] MAC wave"); p = p + 1; end else begin $display("[FAIL] MAC wave"); f = f + 1; end
    $display("PASS=%0d FAIL=%0d", p, f);
    if (f > 0) $fatal(1);
    $finish;
  end
endmodule
VEOF

SRCS=(
  tb/tb_next_best_chip.v
  rtl/next_best_chip_top.v
  rtl/wishbone/wb_b4_csr_interconnect.v
  rtl/heartbeat_64bit_radial_ring.v
  rtl/noc_route_xy.sv
  rtl/noc_router_node.v
  rtl/phoenix_512bit_supertower.v
  rtl/phoenix_hbm_omni_4bit_slice.v
  "$HOME/github/New-Breed-Phoenix-Omni-Project-/phoenix_hbm_omni_4bit.v"
)
for f in "$HOME/github/Hertzbeat/rtl/hertzbeat_core/"*.v; do
  [ -e "$f" ] && SRCS+=("$f")
done

EXISTING=()
for s in "${SRCS[@]}"; do
  [ -e "$s" ] && EXISTING+=("$s")
done

iverilog -g2012 -o sim_next_best "${EXISTING[@]}"
vvp sim_next_best
