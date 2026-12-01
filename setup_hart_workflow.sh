#!/usr/bin/env bash
set -e

echo "=== 1. Verifying repository root ==="
cd ~/github/All-In-One-Full-Die-SoC

echo "=== 2. Creating HART directory and baseline spec ==="
mkdir -p hart
if [ ! -f hart/HART_SPEC.md ]; then
  cat << 'SPEC' > hart/HART_SPEC.md
# HART (High-Speed Asynchronous Rudimentary Telemetry)

## Overview
Asynchronous, low-overhead telemetry block for continuous die-level monitoring without stalling primary compute paths.

## Core Interfaces
- Clocking: Asynchronous / CDC-safe
- Data Path: Rudimentary packetized telemetry stream
- Target: All-In-One-Full-Die-SoC
SPEC
  echo "Created hart/HART_SPEC.md"
else
  echo "hart/HART_SPEC.md already exists, keeping existing file."
fi

echo "=== 3. Creating GitHub Actions workflow ==="
mkdir -p .github/workflows
cat << 'WORKFLOW' > .github/workflows/hart_build.yml
name: HART Telemetry Build & Verify

on:
  push:
    branches: [ main ]
  workflow_dispatch:

jobs:
  build-hart:
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Verify or Generate HART Telemetry Files
        run: |
          mkdir -p hart
          if [ ! -f hart/HART_SPEC.md ]; then
            echo "# HART (High-Speed Asynchronous Rudimentary Telemetry)" > hart/HART_SPEC.md
          fi
          ls -la hart/

      - name: Commit and push updated artifacts
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "github-actions[bot]@://github.com"
          git add hart/
          git diff --quiet && git diff --staged --quiet || (git commit -m "Auto-update HART telemetry artifacts" && git push)
WORKFLOW
echo "Created .github/workflows/hart_build.yml (with permissions: contents: write included)"

echo "=== 4. Staging, committing, and pushing to GitHub ==="
git add -f hart/ .github/workflows/hart_build.yml setup_hart_workflow.sh
if git diff --staged --quiet; then
  echo "Nothing new to commit—already up to date."
else
  git commit -m "Add HART setup script and GitHub Actions workflow"
  git push -u origin HEAD
  echo "Successfully pushed to GitHub!"
fi
