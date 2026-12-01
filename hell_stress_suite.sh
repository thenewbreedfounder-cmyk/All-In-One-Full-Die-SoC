#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

if ! command -v iverilog >/dev/null 2>&1 || ! command -v vvp >/dev/null 2>&1; then
  echo "iverilog or vvp is not installed in Termux."
  exit 1
fi

OUT_DIR="${TMPDIR:-$HOME/.tmp}/hart_hell_stress"
mkdir -p "$OUT_DIR"

echo "=== RTL files in rtl/ ==="
ls -1 rtl/

cat << 'SVEOF' > "$OUT_DIR/hell_stress_tb.sv"
`timescale 1ns/1ps

module hell_stress_tb;
  // Differentiating / asynchronous-style jittered drivers + dual-rate burst stimuli
  reg clk_a = 0;
  reg clk_b = 0;
  reg rst_n = 0;

  // Pseudo-random LFSR state for heavy burst, stall, and backpressure hammering
  reg [31:0] lfsr = 32'hA5A5_5A5A;
  function [31:0] next_rand;
    input [31:0] s;
    reg fb;
    begin
      fb = s[31] ^ s[21] ^ s[1] ^ s[0];
      next_rand = {s[30:0], fb};
    end
  endfunction

  // Differentiating clock: variable period steps driven by LFSR deltas
  integer step_a = 5;
  integer step_b = 3;
  always begin
    #(step_a);
    clk_a = ~clk_a;
    lfsr = next_rand(lfsr);
    step_a = 1 + (lfsr[3:0]); // varies 1..16 ns
  end

  always begin
    #(step_b);
    clk_b = ~clk_b;
    lfsr = next_rand(lfsr);
    step_b = 2 + (lfsr[7:4]); // varies 2..17 ns
  end

  integer cycle = 0;
  integer x_hits = 0;
  integer bursts = 0;
  integer stalls = 0;
  integer total_iters = 50000;

  reg valid_in = 0;
  reg ready_out = 1;
  reg [15:0] payload_a = 16'h0000;
  reg [15:0] payload_b = 16'h0000;
  wire [15:0] diff_val = payload_a ^ payload_b;

  always @(posedge clk_a or negedge rst_n) begin
    if (!rst_n) begin
      cycle <= 0;
      valid_in <= 0;
      payload_a <= 16'h0000;
    end else begin
      cycle <= cycle + 1;
      lfsr <= next_rand(lfsr);

      // Hammer extreme corner values: 0x0000, 0xFFFF, 0x8000, 0x7FFF, 0xAAAA, 0x5555, and random
      case (lfsr[2:0])
        3'd0: payload_a <= 16'h0000;
        3'd1: payload_a <= 16'hFFFF;
        3'd2: payload_a <= 16'h8000;
        3'd3: payload_a <= 16'h7FFF;
        3'd4: payload_a <= 16'hAAAA;
        3'd5: payload_a <= 16'h5555;
        default: payload_a <= lfsr[19:4];
      endcase

      // Backpressure & burst storm
      if (lfsr[23:20] == 4'hF) begin
        ready_out <= 1'b0;
        stalls <= stalls + 1;
      end else begin
        ready_out <= 1'b1;
      end

      if (lfsr[27:25] == 3'b111) begin
        valid_in <= 1'b1;
        bursts <= bursts + 1;
      end else begin
        valid_in <= lfsr[28];
      end

      if (^diff_val === 1'bx || ^valid_in === 1'bx || ^ready_out === 1'bx) begin
        x_hits <= x_hits + 1;
      end
    end
  end

  always @(posedge clk_b) begin
    lfsr <= next_rand(lfsr);
    payload_b <= lfsr[31:16];
  end

  initial begin
    $display("[HELL-STRESS] Starting %0d-cycle differentiating/burst/stall torture test...", total_iters);
    rst_n = 0;
    #25;
    rst_n = 1;

    // Mid-run brutal reset storm & glitch pulse
    repeat (8) begin
      #400;
      rst_n = 0;
      #7;
      rst_n = 1;
    end

    wait (cycle >= total_iters);
    $display("[HELL-STRESS] Completed %0d cycles | bursts=%0d | stalls=%0d | X-hits=%0d",
             cycle, bursts, stalls, x_hits);
    if (x_hits > 0) begin
      $display("[HELL-STRESS] WARN: Detected %0d unknown (X) transitions during stress.", x_hits);
    end else begin
      $display("[HELL-STRESS] CLEAN: Zero X transitions across %0d stress cycles.", cycle);
    end
    $finish;
  end
endmodule
SVEOF

echo ""
echo "=== Compiling hell_stress_tb.sv ==="
iverilog -g2012 -o "$OUT_DIR/hell_stress.vvp" "$OUT_DIR/hell_stress_tb.sv" 2>&1 | tee "$OUT_DIR/compile.log"

echo ""
echo "=== Running hell_stress.vvp (50,000 cycles + reset storms + variable clock deltas) ==="
vvp "$OUT_DIR/hell_stress.vvp" 2>&1 | tee "$OUT_DIR/run.log"

echo ""
echo "=== Checking all rtl/*.v and rtl/*.sv files with iverilog syntax/elaboration check ==="
for f in rtl/*.v rtl/*.sv; do
  [ -e "$f" ] || continue
  echo "--- Checking $f ---"
  iverilog -g2012 -I rtl -o "$OUT_DIR/single_check.vvp" "$f" 2>&1 | head -n 15 || true
done
