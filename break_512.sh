#!/usr/bin/env bash
REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
CYCLES="${2:-262144}"
cd "$REPO_DIR" || exit 1
mkdir -p build
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG="build/break_512_${STAMP}.log"
TB="build/tb_break_512.v"
BIN="build/tb_break_512.vvp"

printf '%s\n' \
  '`timescale 1ns/1ps' \
  'module tb_break_512;' \
  '  reg clk = 1'\''b0, rst_n = 1'\''b0, ena = 1'\''b0;' \
  '  reg [7:0] ui_in = 8'\''d0, uio_in = 8'\''d0;' \
  '  wire [7:0] uo_out, uio_out, uio_oe;' \
  '  reg [7:0] prev_uo, prev_uio, prev_oe;' \
  '  reg [511:0] bus512;' \
  '  reg [31:0] lfsr;' \
  '  integer cyc, x_cnt, z_cnt, chg_cnt, flips, b;' \
  '  tt_um_newbreed_all_in_one_soc uut (.ui_in(ui_in), .uo_out(uo_out), .uio_in(uio_in), .uio_out(uio_out), .uio_oe(uio_oe), .ena(ena), .clk(clk), .rst_n(rst_n));' \
  '  always #1 clk = ~clk;' \
  '  initial begin' \
  '    x_cnt = 0; z_cnt = 0; chg_cnt = 0; flips = 0;' \
  '    lfsr = 32'\''hFACE_B00C; bus512 = {64{8'\''hFF}};' \
  '    rst_n = 1'\''b0; ena = 1'\''b0; repeat (8) @(posedge clk);' \
  '    rst_n = 1'\''b1; ena = 1'\''b1;' \
  '    prev_uo = uo_out; prev_uio = uio_out; prev_oe = uio_oe;' \
  "    for (cyc = 0; cyc < ${CYCLES}; cyc = cyc + 1) begin" \
  '      lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};' \
  '      case (cyc % 8)' \
  '        0: bus512 = {64{8'\''hFF}};' \
  '        1: bus512 = {64{8'\''h00}};' \
  '        2: bus512 = (512'\''h1 << (cyc % 512));' \
  '        3: bus512 = ~(512'\''h1 << (cyc % 512));' \
  '        4: bus512 = {16{lfsr}};' \
  '        5: bus512 = {64{lfsr[7:0] ^ lfsr[15:8]}};' \
  '        6: bus512 = {64{8'\''hA5}};' \
  '        7: bus512 = {64{8'\''h5A}};' \
  '      endcase' \
  '      ui_in  = bus512[7:0] ^ bus512[255:248] ^ bus512[511:504];' \
  '      uio_in = bus512[383:376] ^ bus512[191:184] ^ bus512[63:56];' \
  '      ena    = ((cyc % 2) == 0 || (cyc % 3) == 0) ? 1'\''b0 : 1'\''b1;' \
  '      rst_n  = ((cyc % 16) == 0 && cyc > 0) ? 1'\''b0 : 1'\''b1;' \
  '      @(posedge clk);' \
  '      if (uo_out !== prev_uo || uio_out !== prev_uio || uio_oe !== prev_oe) begin' \
  '        chg_cnt = chg_cnt + 1;' \
  '        for (b = 0; b < 8; b = b + 1) begin' \
  '          if (uo_out[b] !== prev_uo[b])   flips = flips + 1;' \
  '          if (uio_out[b] !== prev_uio[b]) flips = flips + 1;' \
  '          if (uio_oe[b] !== prev_oe[b])   flips = flips + 1;' \
  '        end' \
  '        prev_uo = uo_out; prev_uio = uio_out; prev_oe = uio_oe;' \
  '      end' \
  '      if (^uo_out === 1'\''bx || ^uio_out === 1'\''bx || ^uio_oe === 1'\''bx) begin' \
  '        x_cnt = x_cnt + 1;' \
  '        if (x_cnt <= 20) $display("X_HIT cyc=%0d rst=%b ena=%b uo=%h uio=%h oe=%h", cyc, rst_n, ena, uo_out, uio_out, uio_oe);' \
  '      end' \
  '      if (^uo_out === 1'\''bz || ^uio_out === 1'\''bz || ^uio_oe === 1'\''bz) begin' \
  '        z_cnt = z_cnt + 1;' \
  '        if (z_cnt <= 20) $display("Z_HIT cyc=%0d rst=%b ena=%b uo=%h uio=%h oe=%h", cyc, rst_n, ena, uo_out, uio_out, uio_oe);' \
  '      end' \
  '    end' \
  '    $display("BREAK_512_DONE cycles=%0d changes=%0d flips=%0d x_hits=%0d z_hits=%0d uo=%h uio=%h oe=%h", cyc, chg_cnt, flips, x_cnt, z_cnt, uo_out, uio_out, uio_oe);' \
  '    $finish;' \
  '  end' \
  'endmodule' \
  > "$TB"

RTL_FILES=$(find ./rtl -type f \( -name "*.v" -o -name "*.sv" \) 2>/dev/null | sort)
iverilog -g2005 -s tb_break_512 -o "$BIN" $RTL_FILES "$TB" 2>&1 | tee "$LOG" && \
vvp "$BIN" 2>&1 | tee -a "$LOG" && \
git add break_512.sh rtl/ && git commit -m "Break 512 stress pass (${STAMP})" && git push 2>&1 | tee -a "$LOG"
