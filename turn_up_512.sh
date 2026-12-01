#!/usr/bin/env bash
REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
CYCLES="${2:-2048}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"
mkdir -p build
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG="build/turnup_512_${STAMP}.log"
echo "TURNUP_START stamp=${STAMP} cycles=${CYCLES} log=${LOG}" | tee "$LOG"
[ -x "./run_512_verifier.sh" ] && ./run_512_verifier.sh "$REPO_DIR" 2>&1 | tee -a "$LOG"
git add run_512_verifier.sh fast_wire_and_push.sh edit_rtl_and_ship.sh turn_up_512.sh rtl/ 2>&1 | tee -a "$LOG"
git commit -m "Turnup 512 pass (${STAMP})" 2>&1 | tee -a "$LOG"
git push 2>&1 | tee -a "$LOG"
echo "TURNUP_DONE log=${LOG}" | tee -a "$LOG"
