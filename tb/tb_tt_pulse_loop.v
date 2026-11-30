`timescale 1ns/1ps
module tb_tt_pulse_loop;
    reg        clk = 0;
    reg        rst_n = 0;
    reg        ena = 1;
    reg  [7:0] ui_in = 8'b0000_0010; // loopback_en = 1
    wire [7:0] uo_out;
    wire [7:0] uio_in;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    // External out-and-back-in jumper: uo_out[0] -> uio_in[1] & ui_in[0]
    reg inject_seed = 0;
    assign uio_in = {4'h3, 1'b0, 1'b1, uo_out[0], 1'b0};

    tt_um_newbreed_all_in_one_soc dut (
        .ui_in   ({6'b101011, 1'b1, uo_out[0] | inject_seed}),
        .uo_out  (uo_out),
        .uio_in  (uio_in),
        .uio_out (uio_out),
        .uio_oe  (uio_oe),
        .ena     (ena),
        .clk     (clk),
        .rst_n   (rst_n)
    );

    always #10 clk = ~clk;

    integer cyc;
    integer pulse_count = 0;
    initial begin
        #25 rst_n = 1;
        // Inject initial seed pulse to start out-and-back-in loop
        @(negedge clk) inject_seed = 1;
        @(negedge clk) inject_seed = 0;
        for (cyc = 0; cyc < 120; cyc = cyc + 1) begin
            @(posedge clk);
            if (uo_out[0]) pulse_count = pulse_count + 1;
        end
        $display("TT Out-and-Back-In Pulse Loop Count: %0d", pulse_count);
        if (pulse_count == 0) begin
            $display("ERROR: No out-and-back-in pulses observed!");
            $finish(1);
        end
        $display("PASS: Tiny Tapeout out-and-back-in pulse loop verified.");
        $finish;
    end
endmodule
