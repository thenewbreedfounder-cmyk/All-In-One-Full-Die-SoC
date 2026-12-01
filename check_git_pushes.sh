#!/usr/bin/env bash

REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"

mkdir -p build
STAMP="$(date +%Y%m%d_%H%M%S)"
CHECK_LOG="build/git_push_check_${STAMP}.log"

echo "GIT_PUSH_CHECK_START stamp=${STAMP} repo=${REPO_DIR} log=${CHECK_LOG}" | tee "$CHECK_LOG"
git status -s 2>&1 | tee -a "$CHECK_LOG"
echo "--- RECENT COMMITS (HEAD vs origin) ---" | tee -a "$CHECK_LOG"
git log -n 6 --oneline --decorate 2>&1 | tee -a "$CHECK_LOG"
echo "--- REMOTE BRANCH STATUS ---" | tee -a "$CHECK_LOG"
git branch -vv 2>&1 | tee -a "$CHECK_LOG"
git remote -v 2>&1 | tee -a "$CHECK_LOG"
echo "GIT_PUSH_CHECK_DONE log=${CHECK_LOG}" | tee -a "$CHECK_LOG"
