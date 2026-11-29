`timescale 1ns/1ps
module tb_stress_4x4;
  reg clk = 0, rst_n = 0, host_flit_valid = 0, phoenix_valid_in = 0;
  reg [3:0] host_dest_x = 0, host_dest_y = 0, phoenix_op_sel = 0;
  reg [63:0] host_flit_data = 0;
  wire [63:0] phoenix_summary_out, egress_flit_data;
  wire [15:0] mac_result_valid_vec;
  wire [31:0] tile0_mac_result, tile48_mac_result;
  wire egress_flit_valid;

  all_in_one_soc_top dut (
    .clk(clk), .rst_n(rst_n),
    .host_dest_x(host_dest_x), .host_dest_y(host_dest_y),
    .host_flit_valid(host_flit_valid), .host_flit_data(host_flit_data),
    .phoenix_valid_in(phoenix_valid_in), .phoenix_op_sel(phoenix_op_sel),
    .phoenix_summary_out(phoenix_summary_out),
    .mac_result_valid_vec(mac_result_valid_vec),
    .tile0_mac_result(tile0_mac_result),
    .tile48_mac_result(tile48_mac_result),
    .egress_flit_data(egress_flit_data),
    .egress_flit_valid(egress_flit_valid)
  );

  always #6.25 clk = ~clk; // Stress at 80 MHz (12.5 ns period)

  integer cyc, trig_hits = 0, egress_hits = 0, x_errors = 0;
  initial begin
    #25 rst_n = 1;
    for (cyc = 0; cyc < 1000; cyc = cyc + 1) begin
      @(negedge clk);
      host_flit_valid  = 1'b1;
      host_dest_x      = cyc[1:0];
      host_dest_y      = cyc[3:2];
      host_flit_data   = {16'h3C00, 16'h4000, cyc[15:0], 8'hA5, cyc[3:2], cyc[1:0]};
      phoenix_valid_in = 1'b1;
      phoenix_op_sel   = cyc[3:0];
      @(posedge clk);
      #1;
      if (|mac_result_valid_vec) trig_hits = trig_hits + 1;
      if (egress_flit_valid)     egress_hits = egress_hits + 1;
      if (^phoenix_summary_out === 1'bx || ^egress_flit_data === 1'bx) x_errors = x_errors + 1;
    end
    $display("STRESS DONE @ 80MHz | Cycles: %0d | MAC Triggers: %0d | Egress Flits: %0d | X-Errors: %0d",
             cyc, trig_hits, egress_hits, x_errors);
    if (x_errors == 0 && trig_hits > 0 && egress_hits > 0)
      $display("RESULT: PASS");
    else
      $display("RESULT: FAIL");
    $finish;
  end
endmodule
