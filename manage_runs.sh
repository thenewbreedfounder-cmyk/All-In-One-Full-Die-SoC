#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

echo "=== Workflow files ==="
ls -1 .github/workflows || true

echo ""
echo "=== Recent workflow runs ==="
gh run list -L 8 --json databaseId,workflowName,status,conclusion,headSha,url

echo ""
echo "=== Active (queued / in_progress) runs ==="
ACTIVE_IDS="$(gh run list -L 12 --json databaseId,status -q '.[] | select(.status == "in_progress" or .status == "queued") | .databaseId')"
if [ -z "$ACTIVE_IDS" ]; then
  echo "No active runs right now."
  exit 0
fi

echo "$ACTIVE_IDS"
echo ""
read -r -p "Enter a run ID to cancel (or press Enter to keep all running): " TARGET_ID
if [ -n "${TARGET_ID:-}" ]; then
  gh run cancel "$TARGET_ID"
  echo "Canceled run $TARGET_ID"
  sleep 2
  gh run list -L 8 --json databaseId,workflowName,status,conclusion
fi
