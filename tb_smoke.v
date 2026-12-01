`timescale 1ns/1ps
module tb_smoke;
  reg clk = 0, rst_n = 0;
  reg [3:0] host_dest_x = 0, host_dest_y = 0;
  reg host_flit_valid = 0;
  reg [63:0] host_flit_data = 0;
  reg phoenix_valid_in = 0;
  reg [3:0] phoenix_op_sel = 0;
  wire [63:0] phoenix_summary_out;
  wire [99:0] mac_result_valid_vec;
  wire [31:0] tile0_mac_result, tile48_mac_result;
  wire [63:0] egress_flit_data;
  wire egress_flit_valid;

  all_in_one_soc_top dut (
    .clk(clk), .rst_n(rst_n),
    .host_dest_x(host_dest_x), .host_dest_y(host_dest_y),
    .host_flit_valid(host_flit_valid), .host_flit_data(host_flit_data),
    .phoenix_valid_in(phoenix_valid_in), .phoenix_op_sel(phoenix_op_sel),
    .phoenix_summary_out(phoenix_summary_out),
    .mac_result_valid_vec(mac_result_valid_vec),
    .tile0_mac_result(tile0_mac_result), .tile48_mac_result(tile48_mac_result),
    .egress_flit_data(egress_flit_data), .egress_flit_valid(egress_flit_valid)
  );

  always #5 clk = ~clk;

  initial begin
    #25 rst_n = 1;
    // Inject 12 flits targeting tiles (0,0) through (9,9)
    repeat (12) begin
      @(posedge clk);
      host_flit_valid <= 1;
      host_flit_data  <= 64'h3F800000_3C00_3C00; // FP32 1.0, FP16 1.0, FP16 1.0
      host_dest_x     <= host_dest_x + 1;
      host_dest_y     <= host_dest_y + 1;
    end
    @(posedge clk) host_flit_valid <= 0;
    phoenix_valid_in <= 1;
    repeat (30) @(posedge clk);
    $display("DONE | valid_vec=%b | tile0=%h | tile_last=%h | phoenix=%h | egress_v=%b",
             mac_result_valid_vec[15:0], tile0_mac_result, tile48_mac_result,
             phoenix_summary_out, egress_flit_valid);
    $finish;
  end
endmodule
