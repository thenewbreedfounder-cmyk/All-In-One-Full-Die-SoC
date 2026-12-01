#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

echo "=== Git status & latest commit ==="
git status -s
git log -n 3 --oneline

echo "=== Check GRID_X / GRID_Y ==="
grep -rnE "GRID_X|GRID_Y" rtl/ || true

echo "=== Latest chip_sim run ==="
gh run list -w "chip_sim.yml" -L 1 --json databaseId,status,conclusion,headSha,url

echo "=== Run finish_check.sh if present ==="
if [ -x ./finish_check.sh ]; then
  ./finish_check.sh || true
fi
