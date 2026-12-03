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
  wb_b4_csr_interconnect u_wb(.clk(sys_clk), .rst_n(sys_rst_n), .wbs_cyc_i(wb_cyc_i), .wbs_stb_i(wb_stb_i), .wbs_we_i(wb_we_i), .wbs_adr_i(wb_adr_i), .wbs_dat_i(wb_dat_i), .wbs_sel_i(4'hF), .wbs_stall_o(), .wbs_ack_o(wb_ack_o), .wbs_dat_o(wb_dat_o), .tile_pulse_en_o(), .tile_cfg_weight_o(), .tile_busy_i(), .hbm_status_i(), .noc_status_i());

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

  cache_bank_64 #(.WIDTH(DATA_W)) u_cm(
    .clk(sys_clk), .rst_n(sys_rst_n), .we(mwe), .re(~mwe),
    .addr(ma), .wdata(mw), .rdata(cr), .ready(ca)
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

  wire [2047:0] st_wide;
  assign st = st_wide[DATA_W-1:0];
  phoenix_512bit_supertower u_ps(
    .clk(sys_clk), .rst_n(sys_rst_n), .central_in_valid(ext_in_valid | ca),
    .op_sel(op_sel), .central_hbm_in({16{mw ^ cr}}), .quad_core_out(st_wide)
  );

  wire rr_valid;
  wire [7:0] rr_charge;
  heartbeat_64bit_radial_ring u_rr(
    .clk(sys_clk), .rst_n(sys_rst_n), .central_in_valid(ext_in_valid | phoenix_valid_out),
    .central_in_data(ring_pulse_in ^ central_hbm_out), .bleed_en(1'b0), .bleed_rate(4'd0),
    .central_out_valid(rr_valid), .central_out_data(ring_pulse_out), .ring_charge_level(rr_charge)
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
        wire [63:0] u_n_flit_out;
        wire        u_n_valid_out;
        wire        u_n_coproc_trig;
        assign nx[I] = u_n_flit_out[15:0];
        noc_router_node u_n(
          .clk(sys_clk), .rst_n(sys_rst_n),
          .router_x(gx[3:0]), .router_y(gy[3:0]),
          .dest_x(4'd0), .dest_y(4'd0),
          .flit_valid_in(tv[I]), .flit_data_in({32'h0, ta[I]}),
          .flit_valid_out(u_n_valid_out), .route_port_out(ny[I]),
          .flit_data_out(u_n_flit_out), .coproc_local_trig(u_n_coproc_trig)
        );
      end
    end
  endgenerate

  nb_bus_buf #(.WIDTH(DATA_W)) u_bo(.in_sig(st ^ cr ^ {8{ring_pulse_out}}), .out_sig(ext_data_out));
  nb_bus_buf #(.WIDTH(32)) u_bw(.in_sig(ta[N-1] ^ {16'h0, nx[N-1]}), .out_sig(mac_wave_acc_out));
  assign ext_ack_out = ca | phoenix_valid_out;
  assign mac_wave_valid_out = tv[N-1];
endmodule
