`timescale 1ns/1ps

module tb_stress_limits;
  reg         clk = 1'b0;
  reg         rst_n = 1'b0;
  reg         ena = 1'b1;
  reg  [7:0]  ui_in = 8'd0;
  reg  [7:0]  uio_in = 8'd0;
  wire [7:0]  uo_out;
  wire [7:0]  uio_out;
  wire [7:0]  uio_oe;

  // Bind top wrapper if present; otherwise instantiate module under test
  tt_um_newbreed_all_in_one_soc uut (
    .ui_in   (ui_in),
    .uo_out  (uo_out),
    .uio_in  (uio_in),
    .uio_out (uio_out),
    .uio_oe  (uio_oe),
    .ena     (ena),
    .clk     (clk),
    .rst_n   (rst_n)
  );

  always #5 clk = ~clk; // 100 MHz sim clock

  integer cyc;
  integer x_hits;
  integer z_hits;
  integer change_count;
  reg [7:0] prev_uo;
  reg [7:0] prev_uio;
  reg [31:0] lfsr;

  initial begin
    x_hits = 0;
    z_hits = 0;
    change_count = 0;
    prev_uo = 8'h00;
    prev_uio = 8'h00;
    lfsr = 32'hA5A5_5A5A;

    // 1. Cold reset
    rst_n = 1'b0;
    ena   = 1'b0;
    ui_in = 8'h00;
    uio_in = 8'h00;
    repeat (4) @(posedge clk);
    rst_n = 1'b1;
    ena   = 1'b1;
    @(posedge clk);

    // 2. Corner patterns: 00, FF, AA, 55, walking bits, uio_in[0] toggles
    for (cyc = 0; cyc < 64; cyc = cyc + 1) begin
      case (cyc % 6)
        0: begin ui_in = 8'h00; uio_in = 8'h00; end
        1: begin ui_in = 8'hFF; uio_in = 8'hFF; end
        2: begin ui_in = 8'hAA; uio_in = 8'h55; end
        3: begin ui_in = 8'h55; uio_in = 8'hAA; end
        4: begin ui_in = (8'h01 << (cyc % 8)); uio_in = (8'h80 >> (cyc % 8)); end
        5: begin ui_in = ~ui_in; uio_in = {7'h00, ~uio_in[0]}; end
      endcase
      @(posedge clk);
      check_outputs(cyc);
    end

    // 3. Mid-stream glitchy reset & enable toggles + PRBS hammer
    for (cyc = 64; cyc < 500; cyc = cyc + 1) begin
      lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
      ui_in  = lfsr[7:0];
      uio_in = lfsr[15:8];
      ena    = (lfsr[16] == 1'b0) ? 1'b0 : 1'b1;
      // Occasional 1-cycle reset pulse
      if ((cyc % 37) == 0) begin
        rst_n = 1'b0;
      end else begin
        rst_n = 1'b1;
      end
      @(posedge clk);
      check_outputs(cyc);
    end

    $display("STRESS_SUMMARY cycles=%0d x_hits=%0d z_hits=%0d output_transitions=%0d final_uo=%h final_uio=%h final_oe=%h",
             cyc, x_hits, z_hits, change_count, uo_out, uio_out, uio_oe);
    $finish;
  end

  task check_outputs;
    input integer c;
    begin
      if (^uo_out === 1'bx || ^uio_out === 1'bx || ^uio_oe === 1'bx) begin
        x_hits = x_hits + 1;
        if (x_hits <= 25) begin
          $display("X_DETECT cyc=%0d rst_n=%b ena=%b ui_in=%h uio_in=%h -> uo=%b uio=%b oe=%b",
                   c, rst_n, ena, ui_in, uio_in, uo_out, uio_out, uio_oe);
        end
      end
      if ((^uo_out === 1'bz) || (^uio_out === 1'bz) || (^uio_oe === 1'bz)) begin
        z_hits = z_hits + 1;
        if (z_hits <= 25) begin
          $display("Z_DETECT cyc=%0d rst_n=%b ena=%b ui_in=%h uio_in=%h -> uo=%b uio=%b oe=%b",
                   c, rst_n, ena, ui_in, uio_in, uo_out, uio_out, uio_oe);
        end
      end
      if ((uo_out !== prev_uo) || (uio_out !== prev_uio)) begin
        change_count = change_count + 1;
        prev_uo = uo_out;
        prev_uio = uio_out;
      end
    end
  endtask
endmodule
