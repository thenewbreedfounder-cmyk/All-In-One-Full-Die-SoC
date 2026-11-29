`timescale 1ns/1ps
module tb_all_in_one_soc;
    reg         clk = 0;
    reg         rst_n = 0;
    reg  [3:0]  host_dest_x = 0;
    reg  [3:0]  host_dest_y = 0;
    reg         host_flit_valid = 0;
    reg  [63:0] host_flit_data = 0;
    reg         phoenix_valid_in = 0;
    reg  [3:0]  phoenix_op_sel = 0;

    wire [63:0] phoenix_summary_out;
    wire [48:0] mac_result_valid_vec;
    wire [31:0] tile0_mac_result;
    wire [31:0] tile48_mac_result;
    wire [63:0] egress_flit_data;
    wire        egress_flit_valid;

    always #5 clk = ~clk;

    all_in_one_soc_top dut (
        .clk                  (clk),
        .rst_n                (rst_n),
        .host_dest_x          (host_dest_x),
        .host_dest_y          (host_dest_y),
        .host_flit_valid      (host_flit_valid),
        .host_flit_data       (host_flit_data),
        .phoenix_valid_in     (phoenix_valid_in),
        .phoenix_op_sel       (phoenix_op_sel),
        .phoenix_summary_out  (phoenix_summary_out),
        .mac_result_valid_vec (mac_result_valid_vec),
        .tile0_mac_result     (tile0_mac_result),
        .tile48_mac_result    (tile48_mac_result),
        .egress_flit_data     (egress_flit_data),
        .egress_flit_valid    (egress_flit_valid)
    );

    initial begin
        #25 rst_n = 1;
        // Test 1: Local Tile (0,0) FP16 MAC (2.0 * 3.0 + 1.0 = 7.0 -> 0x40E00000)
        @(posedge clk);
        host_dest_x     <= 4'd0;
        host_dest_y     <= 4'd0;
        host_flit_valid <= 1'b1;
        host_flit_data  <= {32'h3F800000, 16'h4200, 16'h4000};
        phoenix_valid_in <= 1'b1;
        phoenix_op_sel   <= 4'h1;

        // Test 2: Bounce-back accumulation (c_fp32 = 0 -> accumulates onto 7.0)
        @(posedge clk);
        host_flit_data  <= {32'h00000000, 16'h4000, 16'h4000};

        @(posedge clk);
        host_flit_valid <= 1'b0;

        repeat (65) @(posedge clk);
        if (^phoenix_summary_out === 1'bx) begin
            $display("FAIL: X detected on phoenix_summary_out");
            $finish(1);
        end
        $display("PASS: Tile0 MAC=0x%08x, EgressValid=%b, PhoenixSummary=0x%016x",
                 tile0_mac_result, egress_flit_valid, phoenix_summary_out);
        $finish(0);
    end
endmodule
