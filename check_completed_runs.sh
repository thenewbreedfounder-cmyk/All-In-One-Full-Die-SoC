#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

echo "=== Latest completed workflow runs ==="
gh run list -L 6 --json databaseId,workflowName,status,conclusion,headSha,url

echo ""
echo "=== Failed runs & error lines ==="
FAILED_IDS="$(gh run list -L 6 --json databaseId,conclusion -q '.[] | select(.conclusion == "failure") | .databaseId')"

if [ -z "$FAILED_IDS" ]; then
  echo "No failed runs in the latest 6."
  exit 0
fi

for RID in $FAILED_IDS; do
  echo ""
  echo "--- Run ID: $RID ---"
  gh run view "$RID" --log-failed 2>/dev/null | grep -iE "error|warning|missing|duplicate|mismatch|fail|dpl-|sta|exit code" | tail -n 30 || true
done
