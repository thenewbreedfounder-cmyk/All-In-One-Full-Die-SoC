#!/usr/bin/env bash

REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"

STAMP="$(date +%Y%m%d_%H%M%S)"
mkdir -p build
PUSH_LOG="build/git_push_${STAMP}.log"

echo "GIT_PUSH_START stamp=${STAMP} repo=${REPO_DIR} log=${PUSH_LOG}" | tee "$PUSH_LOG"
git status -s 2>&1 | tee -a "$PUSH_LOG"
git add run_512_verifier.sh wire_next_pass.sh push_verifier_changes.sh rtl/ src/ 2>&1 | tee -a "$PUSH_LOG"
git commit -m "Update 512 verifier and pass scripts (${STAMP})" 2>&1 | tee -a "$PUSH_LOG"
git push 2>&1 | tee -a "$PUSH_LOG"
echo "GIT_PUSH_DONE log=${PUSH_LOG}" | tee -a "$PUSH_LOG"
