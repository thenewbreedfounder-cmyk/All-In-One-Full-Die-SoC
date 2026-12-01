#!/usr/bin/env bash

REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"

mkdir -p build
RUN_ID="$(date +%Y%m%d_%H%M%S)"
VERIFIER_LOG="build/verifier_512_${RUN_ID}.log"
TB_FILE="build/tb_512_stress.v"
SIM_BIN="build/tb_512_stress.vvp"

echo "VERIFIER_START id=${RUN_ID} repo=${REPO_DIR} log=${VERIFIER_LOG}" | tee "$VERIFIER_LOG"

cat > "$TB_FILE" <<'TB_EOF'
`timescale 1ns/1ps

module tb_512_stress;
  reg         clk = 1'b0;
  reg         rst_n = 1'b0;
  reg         ena = 1'b1;
  reg  [7:0]  ui_in = 8'd0;
  reg  [7:0]  uio_in = 8'd0;
  wire [7:0]  uo_out;
  wire [7:0]  uio_out;
  wire [7:0]  uio_oe;

  reg [511:0] bus512;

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

  always #5 clk = ~clk;

  integer cyc;
  integer x_cnt;
  integer z_cnt;
  reg [31:0] lfsr;

  initial begin
    x_cnt = 0;
    z_cnt = 0;
    lfsr = 32'h5125_1251;
    bus512 = 512'd0;

    rst_n = 1'b0;
    ena   = 1'b0;
    ui_in = 8'h00;
    uio_in = 8'h00;
    repeat (4) @(posedge clk);
    rst_n = 1'b1;
    ena   = 1'b1;

    for (cyc = 0; cyc < 512; cyc = cyc + 1) begin
      lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
      if ((cyc % 64) == 0) begin
        case ((cyc / 64) % 4)
          0: bus512 = {64{8'hA5}};
          1: bus512 = (512'h1 << (cyc % 512));
          2: bus512 = {512{1'b1}};
          3: bus512 = {16{lfsr}};
        endcase
      end else begin
        bus512 = {bus512[503:0], lfsr[7:0]};
      end

      ui_in  = bus512[7:0] ^ bus512[255:248];
      uio_in = bus512[511:504] ^ bus512[127:120];
      ena    = (cyc % 23 == 0) ? 1'b0 : 1'b1;
      rst_n  = (cyc == 128 || cyc == 384) ? 1'b0 : 1'b1;

      @(posedge clk);

      if (^uo_out === 1'bx || ^uio_out === 1'bx || ^uio_oe === 1'bx) begin
        x_cnt = x_cnt + 1;
        if (x_cnt <= 25)
          $display("X_512 cyc=%0d rst_n=%b ena=%b ui=%h uio_in=%h uo=%b uio_out=%b oe=%b",
                   cyc, rst_n, ena, ui_in, uio_in, uo_out, uio_out, uio_oe);
      end
      if (^uo_out === 1'bz || ^uio_out === 1'bz || ^uio_oe === 1'bz) begin
        z_cnt = z_cnt + 1;
        if (z_cnt <= 25)
          $display("Z_512 cyc=%0d rst_n=%b ena=%b ui=%h uio_in=%h uo=%b uio_out=%b oe=%b",
                   cyc, rst_n, ena, ui_in, uio_in, uo_out, uio_out, uio_oe);
      end
    end

    $display("VERIFIER_512_DONE cycles=%0d x_hits=%0d z_hits=%0d final_uo=%h final_uio=%h final_oe=%h",
             cyc, x_cnt, z_cnt, uo_out, uio_out, uio_oe);
    $finish;
  end
endmodule
TB_EOF

RTL_FILES=$(find ./rtl -type f \( -name "*.v" -o -name "*.sv" \) 2>/dev/null | sort)

if [ -z "$RTL_FILES" ]; then
  echo "ERROR: no .v or .sv files found under ./rtl or ./src" | tee -a "$VERIFIER_LOG"
else
  iverilog -g2005 -s tb_512_stress -o "$SIM_BIN" $RTL_FILES "$TB_FILE" 2>&1 | tee -a "$VERIFIER_LOG"
  if [ -f "$SIM_BIN" ]; then
    vvp "$SIM_BIN" 2>&1 | tee -a "$VERIFIER_LOG"
  else
    echo "COMPILE_FAILED: $SIM_BIN was not created" | tee -a "$VERIFIER_LOG"
  fi
fi

echo "LOG_SAVED=${VERIFIER_LOG}"
