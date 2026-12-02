#!/usr/bin/env bash
set -e

cd ~/github/All-In-One-Full-Die-SoC
mkdir -p .github/workflows

echo "=== 1. Indexing All Global RTL & Verilog Files (.v / .sv) ==="
find hart src -maxdepth 3 \( -name "*.v" -o -name "*.sv" \) | sort
find tb test -maxdepth 3 \( -name "*.v" -o -name "*.sv" \) 2>/dev/null | sort || true

echo "=== 2. Creating Global RTL & Verilog Workflow (.github/workflows/global_rtl_test.yml) ==="
cat << 'WORKFLOW' > .github/workflows/global_rtl_test.yml
name: Global RTL & Verilog Verification Suite

on:
  push:
    branches: [ main ]
  pull_request:
  workflow_dispatch:

jobs:
  global-rtl-verilog-test:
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

      - name: Discover All Global RTL & Verilog Sources
        id: files
        run: |
          RTL_FILES=$(find hart src -maxdepth 3 \( -name "*.v" -o -name "*.sv" \) | sort | tr '\n' ' ')
          echo "rtl=$RTL_FILES" >> $GITHUB_OUTPUT
          echo "Discovered RTL sources: $RTL_FILES"

      - name: Global Verilator Multi-File Lint (SystemVerilog + Verilog)
        run: |
          verilator --lint-only -Wall -Wno-DECLFILENAME \
            --top-module tt_um_newbreed_all_in_one_soc \
            ${{ steps.files.outputs.rtl }}

      - name: Global Icarus Verilog Compile & Elaboration Check (-g2012)
        run: |
          iverilog -g2012 -Wall -s tt_um_newbreed_all_in_one_soc \
            -o global_elab.vvp \
            ${{ steps.files.outputs.rtl }}
          rm -f global_elab.vvp

      - name: Run Global Cocotb RTL Testbench
        run: |
          if [ -f "test/Makefile" ]; then
            cd test && make -B
          fi

      - name: Run Native Verilog Testbench (tb/sim_hertzbeat_mac.v)
        run: |
          if [ -f "./scripts/run_chip.sh" ]; then
            chmod +x ./scripts/run_chip.sh
            ./scripts/run_chip.sh
          fi

      - name: Global Yosys Synthesis & Optimization Check
        run: |
          yosys -p "read_verilog -sv ${{ steps.files.outputs.rtl }}; synth -top tt_um_newbreed_all_in_one_soc; opt -full; check; stat"
WORKFLOW

echo "=== 3. Running Local Verilog Elaboration Check (if iverilog is installed) ==="
if command -v iverilog >/dev/null 2>&1; then
  RTL_LIST=$(find hart src -maxdepth 3 \( -name "*.v" -o -name "*.sv" \) | sort)
  iverilog -g2012 -s tt_um_newbreed_all_in_one_soc -o /tmp/global_check.vvp $RTL_LIST && rm -f /tmp/global_check.vvp
  echo "Local Icarus Verilog elaboration PASSED!"
else
  echo "iverilog not installed locally—GitHub Actions will run the full suite on push."
fi

echo "=== 4. Committing & Pushing Global Workflow Test to GitHub ==="
git add .github/workflows/global_rtl_test.yml run_global_workflow_test.sh
git commit -m "Add global multi-file RTL & Verilog verification workflow (Verilator, Icarus, Cocotb, Yosys)"
git push -u origin HEAD
echo "DONE! Global RTL & Verilog workflow test is live on GitHub."
