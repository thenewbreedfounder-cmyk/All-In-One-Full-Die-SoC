#!/usr/bin/env bash
set -e

cd ~/github/All-In-One-Full-Die-SoC
mkdir -p .github/workflows

echo "=== 1. Creating Official Tiny Tapeout GDS & Precheck Workflow (.github/workflows/gds.yaml) ==="
cat << 'WORKFLOW' > .github/workflows/gds.yaml
name: Tiny Tapeout GDS & Precheck Test

on:
  push:
    branches: [ main ]
  workflow_dispatch:

jobs:
  gds:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
        with:
          submodules: recursive

      - name: Build GDS (Tiny Tapeout Hardening)
        uses: TinyTapeout/tt-gds-action@ttsky25b

  precheck:
    needs: gds
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
        with:
          submodules: recursive

      - name: Run Tiny Tapeout Precheck
        uses: TinyTapeout/tt-gds-action/precheck@ttsky25b

  gl_test:
    needs: gds
    runs-on: ubuntu-latest
    if: hashFiles('test/tb.v') != ''
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
        with:
          submodules: recursive

      - name: Run Gate-Level Testbench
        uses: TinyTapeout/tt-gds-action/gl_test@ttsky25b
WORKFLOW

echo "=== 2. Committing & Pushing Tiny Tapeout Test Workflow ==="
git add .github/workflows/gds.yaml add_tt_gds_test.sh
git commit -m "Add official Tiny Tapeout GDS hardening, precheck, and gate-level test workflow"
git push -u origin HEAD
echo "DONE! Open your GitHub Actions tab to watch the Tiny Tapeout GDS & Precheck test live."
