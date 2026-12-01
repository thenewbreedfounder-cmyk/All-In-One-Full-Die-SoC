#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"
echo "=== RTL files ==="
ls -1 rtl/
echo ""
echo "=== Modules defined in rtl/ ==="
grep -rnE "^[[:space:]]*module[[:space:]]+[a-zA-Z0-9_]+" rtl/ || true
echo ""
echo "=== next_best_chip_top.v ==="
nl -ba rtl/next_best_chip_top.v || true
echo ""
echo "=== tt_um_newbreed_all_in_one_soc.v ==="
nl -ba rtl/tt_um_newbreed_all_in_one_soc.v || true
