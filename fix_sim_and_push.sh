#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

mkdir -p rtl/hertzbeat_core .github/workflows

if [ -f "$HOME/github/Hertzbeat/rtl/hertzbeat_core/hertzbeat_fp16_mac_unit.v" ]; then
  cp -f "$HOME/github/Hertzbeat/rtl/hertzbeat_core/hertzbeat_fp16_mac_unit.v" rtl/hertzbeat_core/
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
          shopt -s nullglob
          SRCS=(
            tb/*.v
            rtl/*.v
            rtl/*.sv
            rtl/wishbone/*.v
            rtl/hertzbeat_core/*.v
          )
          shopt -u nullglob
          printf 'Sources:\n%s\n' "${SRCS[@]}"
          iverilog -g2012 -o sim_next_best "${SRCS[@]}"

      - name: Run simulation
        run: vvp sim_next_best
YEOF

git add rtl/hertzbeat_core .github/workflows/chip_sim.yml
git commit -m "Include hertzbeat_core RTL in chip_sim workflow" || true
git push
