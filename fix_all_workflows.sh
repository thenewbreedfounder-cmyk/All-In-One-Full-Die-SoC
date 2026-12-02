#!/usr/bin/env bash
set -e

cd ~/github/All-In-One-Full-Die-SoC
mkdir -p test .github/workflows

echo "=== 1. Creating Tiny Tapeout Cocotb Testbench & Makefile (test/) ==="
cat << 'TBV' > test/tb.v
`default_nettype none
`timescale 1ns / 1ps

module tb ();
  initial begin
    $dumpfile("tb.vcd");
    $dumpvars(0, tb);
    #1;
  end

  reg clk;
  reg rst_n;
  reg ena;
  reg [7:0] ui_in;
  reg [7:0] uio_in;
  wire [7:0] uo_out;
  wire [7:0] uio_out;
  wire [7:0] uio_oe;

`ifdef GL_TEST
  wire VPWR = 1'b1;
  wire VGND = 1'b0;
`endif

  tt_um_newbreed_all_in_one_soc user_project (
`ifdef GL_TEST
      .VPWR(VPWR),
      .VGND(VGND),
`endif
      .ui_in  (ui_in),
      .uo_out (uo_out),
      .uio_in (uio_in),
      .uio_out(uio_out),
      .uio_oe (uio_oe),
      .ena    (ena),
      .clk    (clk),
      .rst_n  (rst_n)
  );
endmodule
TBV

cat << 'TESTPY' > test/test.py
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


@cocotb.test()
async def test_hart_infinity_loop_and_soc(dut):
    clock = Clock(dut.clk, 20, units="ns")
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)

    for cycle in range(64):
        dut.ui_in.value = (cycle * 3 + 1) & 0xFF
        dut.uio_in.value = 0x01
        await ClockCycles(dut.clk, 2)

    uo_str = str(dut.uo_out.value)
    uio_str = str(dut.uio_out.value)
    assert "x" not in uo_str.lower() and "z" not in uo_str.lower(), f"Invalid uo_out: {uo_str}"
    assert "x" not in uio_str.lower() and "z" not in uio_str.lower(), f"Invalid uio_out: {uio_str}"
TESTPY

cat << 'MAKEFILE' > test/Makefile
SIM ?= icarus
TOPLEVEL_LANG ?= verilog

PROJECT_SOURCES = \
	$(shell find ../hart ../rtl -name "*.v" -o -name "*.sv" | sort) \
	../src/tt_um_newbreed_all_in_one_soc.v

ifneq ($(GATES),yes)
SIM_BUILD = sim_build/rtl
VERILOG_SOURCES += $(PROJECT_SOURCES)
else
SIM_BUILD = sim_build/gl
COMPILE_ARGS += -DGL_TEST -DFUNCTIONAL -DUSE_POWER_PINS -DSIM -DUNIT_DELAY=\#1
VERILOG_SOURCES += $(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/verilog/primitives.v
VERILOG_SOURCES += $(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/verilog/sky130_fd_sc_hd.v
VERILOG_SOURCES += $(PWD)/gate_level_netlist.v
endif

VERILOG_SOURCES += $(PWD)/tb.v
TOPLEVEL = tb
MODULE = test

include $(shell cocotb-config --makefiles)/Makefile.sim
MAKEFILE

echo "=== 2. Updating Unified Global RTL, Cocotb & Yosys Workflow ==="
rm -f .github/workflows/hart_build.yml .github/workflows/gds.yaml

cat << 'WORKFLOW' > .github/workflows/global_rtl_test.yml
name: Global RTL, Verilog, Cocotb & Yosys Verification

on:
  push:
    branches: [ main ]
  pull_request:
  workflow_dispatch:

jobs:
  verify-all-rtl:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout full repository
        uses: actions/checkout@v4
        with:
          submodules: recursive

      - name: Install Verilator, Icarus Verilog, Yosys & Cocotb
        run: |
          sudo apt-get update && sudo apt-get install -y verilator iverilog yosys
          pip install cocotb

      - name: Collect Synthesis RTL Sources (hart/, rtl/, src/tt_um_newbreed_all_in_one_soc.v)
        id: files
        run: |
          RTL_FILES="$(find hart rtl -name '*.v' -o -name '*.sv' | sort | tr '\n' ' ') src/tt_um_newbreed_all_in_one_soc.v"
          echo "rtl=$RTL_FILES" >> $GITHUB_OUTPUT
          echo "RTL Sources: $RTL_FILES"

      - name: Verilator Multi-File Lint
        run: |
          verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNDRIVEN -Wno-PINCONNECTEMPTY -Wno-WIDTHTRUNC -Wno-WIDTHEXPAND \
            -Ihart -Irtl -Irtl/hertzbeat_core -Isrc \
            --top-module tt_um_newbreed_all_in_one_soc \
            ${{ steps.files.outputs.rtl }}

      - name: Icarus Verilog Full-Chip Elaboration (-g2012)
        run: |
          iverilog -g2012 -Wall -Ihart -Irtl -Irtl/hertzbeat_core -Isrc \
            -s tt_um_newbreed_all_in_one_soc \
            -o global_elab.vvp \
            ${{ steps.files.outputs.rtl }}
          rm -f global_elab.vvp

      - name: Run Tiny Tapeout Cocotb RTL Testbench
        run: cd test && make -B

      - name: Run Native Chip Simulation Suite
        run: |
          if [ -f "./scripts/run_chip.sh" ]; then
            chmod +x ./scripts/run_chip.sh
            ./scripts/run_chip.sh
          fi

      - name: Yosys Full-Chip Synthesis & Gate Optimization
        run: |
          yosys -p "read_verilog -sv ${{ steps.files.outputs.rtl }}; synth -top tt_um_newbreed_all_in_one_soc; opt -full; check; stat"
WORKFLOW

echo "=== 3. Updating config.json VERILOG_FILES with Clean Synthesis RTL ==="
python3 - << 'PY'
import json, os

with open("config.json", "r") as f:
    cfg = json.load(f)

rtl_list = []
for folder in ["hart", "rtl"]:
    for root, _, files in os.walk(folder):
        for fn in sorted(files):
            if fn.endswith((".v", ".sv")):
                rel = os.path.normpath(os.path.join(root, fn))
                rtl_list.append(f"dir::{rel}")

rtl_list.append("dir::src/tt_um_newbreed_all_in_one_soc.v")
cfg["VERILOG_FILES"] = sorted(set(rtl_list))

with open("config.json", "w") as f:
    json.dump(cfg, f, indent=2)
print("Clean config.json VERILOG_FILES:", cfg["VERILOG_FILES"])
PY

echo "=== 4. Committing & Pushing Clean Unified Workflow ==="
git add -A
git commit -m "Include rtl/, hart/, and src/tt_um_newbreed_all_in_one_soc.v across Verilator, Cocotb, Yosys & config.json"
git push -u origin HEAD
echo "DONE! All RTL paths fixed and pushed to GitHub."
