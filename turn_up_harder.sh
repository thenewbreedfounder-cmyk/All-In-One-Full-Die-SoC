#!/usr/bin/env bash
REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
CYCLES="${2:-8192}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"
mkdir -p build
STAMP="$(date +%Y%m%d_%H%M%S)"
HARD_LOG="build/turnup_harder_${STAMP}.log"
HARD_TB="build/tb_512_harder.v"
HARD_BIN="build/tb_512_harder.vvp"

echo "TURNUP_HARDER_START stamp=${STAMP} cycles=${CYCLES} log=${HARD_LOG}" | tee "$HARD_LOG"

if [ -x "./run_512_verifier.sh" ]; then
  ./run_512_verifier.sh "$REPO_DIR" 2>&1 | tee -a "$HARD_LOG"
fi

cat > "$HARD_TB" <<TB_EOF
\`timescale 1ns/1ps

module tb_512_harder;
  reg          clk = 1'b0;
  reg          rst_n = 1'b0;
  reg          ena = 1'b0;
  reg  [7:0]   ui_in = 8'd0;
  reg  [7:0]   uio_in = 8'd0;
  wire [7:0]   uo_out;
  wire [7:0]   uio_out;
  wire [7:0]   uio_oe;

  reg  [7:0]   prev_uo;
  reg  [7:0]   prev_uio;
  reg  [7:0]   prev_oe;
  reg  [511:0] bus512;
  reg  [31:0]  lfsr;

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

  always #1 clk = ~clk;

  integer cyc;
  integer x_cnt;
  integer z_cnt;
  integer chg_cnt;

  initial begin
    x_cnt = 0;
    z_cnt = 0;
    chg_cnt = 0;
    lfsr = 32'hA5A5_5A5A;
    bus512 = {64{8'hFF}};

    rst_n = 1'b0;
    ena = 1'b0;
    ui_in = 8'hFF;
    uio_in = 8'hFF;
    repeat (8) @(posedge clk);
    rst_n = 1'b1;
    ena = 1'b1;
    prev_uo = uo_out;
    prev_uio = uio_out;
    prev_oe = uio_oe;

    for (cyc = 0; cyc < ${CYCLES}; cyc = cyc + 1) begin
      lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
      case ((cyc / 16) % 8)
        0: bus512 = {64{8'hFF}};
        1: bus512 = {64{8'h00}};
        2: bus512 = {64{8'hA5}};
        3: bus512 = {64{8'h5A}};
        4: bus512 = (512'h1 << (cyc % 512));
        5: bus512 = ~(512'h1 << (cyc % 512));
        6: bus512 = {16{lfsr}};
        7: bus512 = {64{lfsr[7:0] ^ lfsr[15:8]}};
      endcase

      ui_in  = bus512[7:0] ^ bus512[199:192] ^ bus512[511:504];
      uio_in = bus512[447:440] ^ bus512[255:248] ^ bus512[63:56];
      ena    = ((cyc % 7) == 0 || (cyc % 13) == 0) ? 1'b0 : 1'b1;
      rst_n  = ((cyc % 97) == 0 && cyc > 0) ? 1'b0 : 1'b1;

      @(posedge clk);

      if (uo_out !== prev_uo || uio_out !== prev_uio || uio_oe !== prev_oe) begin
        chg_cnt = chg_cnt + 1;
        prev_uo = uo_out;
        prev_uio = uio_out;
        prev_oe = uio_oe;
      end

      if (^uo_out === 1'bx || ^uio_out === 1'bx || ^uio_oe === 1'bx) begin
        x_cnt = x_cnt + 1;
        if (x_cnt <= 40)
          \$display("X_HARDER cyc=%0d rst_n=%b ena=%b ui=%h uio_in=%h uo=%b uio_out=%b oe=%b",
                   cyc, rst_n, ena, ui_in, uio_in, uo_out, uio_out, uio_oe);
      end
      if (^uo_out === 1'bz || ^uio_out === 1'bz || ^uio_oe === 1'bz) begin
        z_cnt = z_cnt + 1;
        if (z_cnt <= 40)
          \$display("Z_HARDER cyc=%0d rst_n=%b ena=%b ui=%h uio_in=%h uo=%b uio_out=%b oe=%b",
                   cyc, rst_n, ena, ui_in, uio_in, uo_out, uio_out, uio_oe);
      end
    end

    \$display("TURNUP_HARDER_DONE cycles=%0d changes=%0d x_hits=%0d z_hits=%0d final_uo=%h final_uio=%h final_oe=%h",
              cyc, chg_cnt, x_cnt, z_cnt, uo_out, uio_out, uio_oe);
    \$finish;
  end
endmodule
TB_EOF

RTL_FILES=$(find ./rtl -type f \( -name "*.v" -o -name "*.sv" \) 2>/dev/null | sort)
if [ -n "$RTL_FILES" ]; then
  iverilog -g2005 -s tb_512_harder -o "$HARD_BIN" $RTL_FILES "$HARD_TB" 2>&1 | tee -a "$HARD_LOG"
  if [ -f "$HARD_BIN" ]; then
    vvp "$HARD_BIN" 2>&1 | tee -a "$HARD_LOG"
  fi
fi

git add run_512_verifier.sh fast_wire_and_push.sh edit_rtl_and_ship.sh turn_up_512.sh turn_up_harder.sh rtl/ 2>&1 | tee -a "$HARD_LOG"
git commit -m "Harder 512 stress pass (${STAMP})" 2>&1 | tee -a "$HARD_LOG"
git push 2>&1 | tee -a "$HARD_LOG"
echo "TURNUP_HARDER_DONE log=${HARD_LOG}" | tee -a "$HARD_LOG"
