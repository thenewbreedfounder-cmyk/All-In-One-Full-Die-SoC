#!/usr/bin/env bash
REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"
mkdir -p build
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG="build/fast_pass_${STAMP}.log"
echo "FAST_PASS_START stamp=${STAMP} log=${LOG}" | tee "$LOG"
[ -x "./run_512_verifier.sh" ] && ./run_512_verifier.sh "$REPO_DIR" 2>&1 | tee -a "$LOG"
git add run_512_verifier.sh fast_wire_and_push.sh rtl/ 2>&1 | tee -a "$LOG"
git commit -m "Fast 512 wiring pass (${STAMP})" 2>&1 | tee -a "$LOG"
git push 2>&1 | tee -a "$LOG"
echo "FAST_PASS_DONE log=${LOG}" | tee -a "$LOG"
