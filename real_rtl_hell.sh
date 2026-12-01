#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

WORK_DIR="${TMPDIR:-$HOME/.tmp}/hart_real_hell"
mkdir -p "$WORK_DIR"

echo "=== 1. Inventory RTL modules & ports ==="
grep -rnE "^[[:space:]]*(module|input|output|inout|parameter|localparam)" rtl/ || true

echo ""
echo "=== 2. Full bundle elaboration (iverilog -g2012) ==="
iverilog -g2012 -Wall -I rtl -o "$WORK_DIR/all_rtl.vvp" rtl/*.v rtl/*.sv 2>&1 | tee "$WORK_DIR/elab.log" || true

echo ""
echo "=== 3. Unresolved modules & parameter errors ==="
grep -iE "error:|unknown module|parameter .* not found|port .* does not exist" "$WORK_DIR/elab.log" | sort -u || true

echo ""
echo "=== 4. Lint / hazard scan across rtl/ (latches, blocking in sequential, undriven/width clues) ==="
grep -rnE "always_latch|@[[:space:]]*\(\*[[:space:]]*\)" rtl/ || true
echo "--- Sequential blocks using '=' instead of '<=' ---"
awk '/always[[:space:]]*@\(posedge|always[[:space:]]*@\(negedge|always_ff/{flag=1} /end/{flag=0} flag && /[^=!<>]=[^=]/ {print FILENAME ":" FNR ":" $0}' rtl/*.v rtl/*.sv 2>/dev/null | head -n 40 || true
