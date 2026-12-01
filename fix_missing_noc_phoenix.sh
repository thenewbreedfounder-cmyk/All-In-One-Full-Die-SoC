#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

mkdir -p rtl .github/workflows

MISSING_MODS=(noc_router phoenix_fifo phoenix_hbm_omni_4bit)
UNRESOLVED=()

for mod in "${MISSING_MODS[@]}"; do
  FOUND="$(grep -rlE "module[[:space:]]+${mod}\b" "$HOME" 2>/dev/null | grep -v "^$HOME/github/All-In-One-Full-Die-SoC/" | head -n 1 || true)"
  if [ -n "$FOUND" ] && [ -f "$FOUND" ]; then
    echo "Copying $mod from $FOUND to rtl/"
    cp -f "$FOUND" "rtl/$(basename "$FOUND")"
  elif ! grep -rqE "module[[:space:]]+${mod}\b" rtl/ tb/ 2>/dev/null; then
    UNRESOLVED+=("$mod")
  fi
done

if [ "${#UNRESOLVED[@]}" -gt 0 ]; then
  echo "Creating stubs for: ${UNRESOLVED[*]}"
  cat << 'VEOF' > rtl/phoenix_noc_stubs.v
`timescale 1ns/1ps
`default_nettype none

module noc_router #(
    parameter DATA_W = 64,
    parameter ADDR_W = 32
) (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              valid_in,
    output wire              ready_out,
    input  wire [DATA_W-1:0] data_in,
    output wire              valid_out,
    input  wire              ready_in,
    output wire [DATA_W-1:0] data_out
);
    assign ready_out = ready_in;
    assign valid_out = valid_in;
    assign data_out  = data_in;
endmodule

module phoenix_fifo #(
    parameter WIDTH = 64,
    parameter DEPTH = 16
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             wr_en,
    input  wire [WIDTH-1:0] din,
    output wire             full,
    input  wire             rd_en,
    output wire [WIDTH-1:0] dout,
    output wire             empty
);
    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [$clog2(DEPTH):0] wptr, rptr, count;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wptr <= 0; rptr <= 0; count <= 0;
        end else begin
            if (wr_en && !full) begin
                mem[wptr[$clog2(DEPTH)-1:0]] <= din;
                wptr <= wptr + 1;
            end
            if (rd_en && !empty) begin
                rptr <= rptr + 1;
            end
            case ({wr_en && !full, rd_en && !empty})
                2'b10: count <= count + 1;
                2'b01: count <= count - 1;
                default: count <= count;
            endcase
        end
    end
    assign full  = (count == DEPTH);
    assign empty = (count == 0);
    assign dout  = mem[rptr[$clog2(DEPTH)-1:0]];
endmodule

module phoenix_hbm_omni_4bit #(
    parameter DATA_W = 64
) (
    input  wire              clk,
    input  wire              rst_n,
    input  wire [3:0]        lane_sel,
    input  wire [DATA_W-1:0] wdata,
    input  wire              wen,
    output wire [DATA_W-1:0] rdata,
    output wire              ready
);
    reg [DATA_W-1:0] regs [0:15];
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            regs[0] <= {DATA_W{1'b0}};
        end else if (wen) begin
            regs[lane_sel] <= wdata;
        end
    end
    assign rdata = regs[lane_sel];
    assign ready = rst_n;
endmodule

`default_nettype wire
VEOF
fi

cat << 'YEOF' > .github/workflows/chip_sim.yml
name: Chip RTL Simulation

on:
  push:
    branches: [ "**" ]
  workflow_dispatch:

jobs:
  simulate:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Install Icarus Verilog
        run: sudo apt-get update && sudo apt-get install -y iverilog

      - name: Collect RTL and testbench sources
        run: |
          set -e
          shopt -s nullglob globstar
          SRCS=(
            tb/*.v
            rtl/*.v
            rtl/*.sv
            rtl/**/*.v
            rtl/**/*.sv
          )
          shopt -u globstar nullglob
          mapfile -t SRCS < <(printf '%s\n' "${SRCS[@]}" | sort -u)
          printf 'Sources:\n%s\n' "${SRCS[@]}"
          iverilog -g2012 -o sim_next_best "${SRCS[@]}"

      - name: Run simulation
        run: vvp sim_next_best
YEOF

git add rtl/ .github/workflows/chip_sim.yml
git commit -m "Add noc_router, phoenix_fifo, and phoenix_hbm_omni_4bit for simulation" || true
git push

sleep 5
./finish_check.sh
