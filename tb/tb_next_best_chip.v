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
