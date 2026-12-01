#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

echo "=== Staging & committing current workspace ==="
git add -A
git commit -m "Sync 9x9 RTL, stubs, and helper scripts to main" || echo "Nothing new to commit"

echo "=== Pulling rebase & pushing to origin/main ==="
git pull --rebase origin main || true
git push -u origin main

echo "=== Latest git HEAD ==="
git log -n 1 --oneline

echo "=== Triggering workflows ==="
for wf in .github/workflows/*.yml .github/workflows/*.yaml; do
  [ -f "$wf" ] || continue
  name="$(basename "$wf")"
  echo "Dispatching $name (if workflow_dispatch supported)..."
  gh workflow run "$name" --ref main 2>/dev/null || true
done

sleep 5

echo "=== Recent workflow runs ==="
gh run list -L 4 --json databaseId,workflowName,status,conclusion,headSha,url
