#!/usr/bin/env bash
REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
CYCLES="${2:-131072}"
cd "$REPO_DIR" || exit 1
mkdir -p build
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG="build/xx_${STAMP}.log"
TB="build/tb_xx.v"
BIN="build/tb_xx.vvp"

printf '%s\n' \
  '`timescale 1ns/1ps' \
  'module tb_xx;' \
  '  reg clk = 1'\''b0, rst_n = 1'\''b0, ena = 1'\''b0;' \
  '  reg [7:0] ui_in = 8'\''d0, uio_in = 8'\''d0;' \
  '  wire [7:0] uo_out, uio_out, uio_oe;' \
  '  reg [7:0] prev_uo, prev_uio, prev_oe;' \
  '  reg [511:0] bus512;' \
  '  reg [31:0] lfsr;' \
  '  integer cyc, x_cnt, z_cnt, chg_cnt, bit_flips, b;' \
  '  tt_um_newbreed_all_in_one_soc uut (.ui_in(ui_in), .uo_out(uo_out), .uio_in(uio_in), .uio_out(uio_out), .uio_oe(uio_oe), .ena(ena), .clk(clk), .rst_n(rst_n));' \
  '  always #1 clk = ~clk;' \
  '  initial begin' \
  '    x_cnt = 0; z_cnt = 0; chg_cnt = 0; bit_flips = 0;' \
  '    lfsr = 32'\''h8BAD_F00D; bus512 = {64{8'\''hC3}};' \
  '    rst_n = 1'\''b0; ena = 1'\''b0; ui_in = 8'\''hC3; uio_in = 8'\''h3C;' \
  '    repeat (8) @(posedge clk);' \
  '    rst_n = 1'\''b1; ena = 1'\''b1;' \
  '    prev_uo = uo_out; prev_uio = uio_out; prev_oe = uio_oe;' \
  "    for (cyc = 0; cyc < ${CYCLES}; cyc = cyc + 1) begin" \
  '      lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};' \
  '      case ((cyc / 2) % 8)' \
  '        0: bus512 = {64{8'\''hFF}};' \
  '        1: bus512 = {64{8'\''h00}};' \
  '        2: bus512 = {64{8'\''hAA}};' \
  '        3: bus512 = {64{8'\''h55}};' \
  '        4: bus512 = (512'\''h1 << (cyc % 512));' \
  '        5: bus512 = ~(512'\''h1 << (cyc % 512));' \
  '        6: bus512 = {16{lfsr}};' \
  '        7: bus512 = {64{lfsr[7:0] ^ lfsr[15:8] ^ lfsr[23:16] ^ lfsr[31:24]}};' \
  '      endcase' \
  '      ui_in  = bus512[23:16] ^ bus512[319:312] ^ bus512[511:504];' \
  '      uio_in = bus512[463:456] ^ bus512[239:232] ^ bus512[15:8];' \
  '      ena    = ((cyc % 2) == 0 || (cyc % 5) == 0) ? 1'\''b0 : 1'\''b1;' \
  '      rst_n  = ((cyc % 32) == 0 && cyc > 0) ? 1'\''b0 : 1'\''b1;' \
  '      @(posedge clk);' \
  '      if (uo_out !== prev_uo || uio_out !== prev_uio || uio_oe !== prev_oe) begin' \
  '        chg_cnt = chg_cnt + 1;' \
  '        for (b = 0; b < 8; b = b + 1) begin' \
  '          if (uo_out[b] !== prev_uo[b])   bit_flips = bit_flips + 1;' \
  '          if (uio_out[b] !== prev_uio[b]) bit_flips = bit_flips + 1;' \
  '          if (uio_oe[b] !== prev_oe[b])   bit_flips = bit_flips + 1;' \
  '        end' \
  '        prev_uo = uo_out; prev_uio = uio_out; prev_oe = uio_oe;' \
  '      end' \
  '      if (^uo_out === 1'\''bx || ^uio_out === 1'\''bx || ^uio_oe === 1'\''bx) x_cnt = x_cnt + 1;' \
  '      if (^uo_out === 1'\''bz || ^uio_out === 1'\''bz || ^uio_oe === 1'\''bz) z_cnt = z_cnt + 1;' \
  '    end' \
  '    $display("XX_DONE cycles=%0d changes=%0d bit_flips=%0d x_hits=%0d z_hits=%0d final_uo=%h final_uio=%h final_oe=%h", cyc, chg_cnt, bit_flips, x_cnt, z_cnt, uo_out, uio_out, uio_oe);' \
  '    $finish;' \
  '  end' \
  'endmodule' \
  > "$TB"

RTL_FILES=$(find ./rtl -type f \( -name "*.v" -o -name "*.sv" \) 2>/dev/null | sort)
iverilog -g2005 -s tb_xx -o "$BIN" $RTL_FILES "$TB" 2>&1 | tee "$LOG" && \
vvp "$BIN" 2>&1 | tee -a "$LOG" && \
git add run_xx.sh rtl/ && git commit -m "Extra extra 512 pass (${STAMP})" && git push 2>&1 | tee -a "$LOG"
