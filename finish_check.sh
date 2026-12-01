#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

SIM_ID="$(gh run list -w "chip_sim.yml" -L 1 --json databaseId -q '.[0].databaseId' 2>/dev/null || true)"
echo "=== LATEST CHIP_SIM RUN: ${SIM_ID:-none} ==="
if [ -n "$SIM_ID" ]; then
  gh run view "$SIM_ID" --json status,conclusion -q '{status: .status, conclusion: .conclusion}'
  CONC="$(gh run view "$SIM_ID" --json conclusion -q '.conclusion')"
  if [ "$CONC" = "failure" ]; then
    gh run view "$SIM_ID" --log-failed | tail -n 60 || true
  fi
fi

echo "=== OPENLANE RUN 46609402783 ==="
gh run view 46609402783 --json status,conclusion,jobs -q '{status: .status, conclusion: .conclusion, jobs: [.jobs[] | {name: .name, status: .status, conclusion: .conclusion}]}' || true
