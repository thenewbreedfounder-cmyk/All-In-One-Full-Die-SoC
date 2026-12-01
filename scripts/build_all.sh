#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"
SRCS=(
  tb/tb_next_best_chip.v
  rtl/next_best_chip_top.v
  rtl/wishbone/wb_b4_csr_interconnect.v
  rtl/heartbeat_64bit_radial_ring.v
  rtl/noc_route_xy.sv
  rtl/noc_router_node.v
  rtl/phoenix_512bit_supertower.v
  rtl/phoenix_hbm_omni_4bit_slice.v
  "$HOME/github/New-Breed-Phoenix-Omni-Project-/phoenix_hbm_omni_4bit.v"
)
for f in "$HOME/github/Hertzbeat/rtl/hertzbeat_core/"*.v; do
  [ -e "$f" ] && SRCS+=("$f")
done
iverilog -g2012 -o sim_next_best "${SRCS[@]}"
vvp sim_next_best
