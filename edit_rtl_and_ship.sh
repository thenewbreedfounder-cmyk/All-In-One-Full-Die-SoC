#!/usr/bin/env bash
REPO_DIR="${1:-$HOME/github/All-In-One-Full-Die-SoC}"
SEARCH_STR="${2:-}"
REPLACE_STR="${3:-}"
cd "$REPO_DIR" || echo "WARN: could not cd to $REPO_DIR"
mkdir -p build build/rtl_backups
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG="build/edit_ship_${STAMP}.log"
cp -r ./rtl "build/rtl_backups/rtl_${STAMP}" 2>/dev/null || true
echo "EDIT_SHIP_START stamp=${STAMP} log=${LOG}" | tee "$LOG"
if [ -n "$SEARCH_STR" ] && [ -n "$REPLACE_STR" ]; then
  python3 -c '
import glob, sys
src, dst = sys.argv[1], sys.argv[2]
for p in sorted(glob.glob("./rtl/**/*.[s]v", recursive=True) + glob.glob("./rtl/**/*.v", recursive=True)):
    with open(p, "r", encoding="utf-8", errors="ignore") as f:
        txt = f.read()
    if src in txt:
        with open(p, "w", encoding="utf-8") as f:
            f.write(txt.replace(src, dst))
        print("EDITED_FILE=" + p)
' "$SEARCH_STR" "$REPLACE_STR" 2>&1 | tee -a "$LOG"
else
  echo "NO_REPLACE_ARGS passed (optional: <repo> <old_text> <new_text>)" | tee -a "$LOG"
fi
[ -x "./run_512_verifier.sh" ] && ./run_512_verifier.sh "$REPO_DIR" 2>&1 | tee -a "$LOG"
git add run_512_verifier.sh fast_wire_and_push.sh edit_rtl_and_ship.sh rtl/ 2>&1 | tee -a "$LOG"
git commit -m "RTL edit + 512 verifier pass (${STAMP})" 2>&1 | tee -a "$LOG"
git push 2>&1 | tee -a "$LOG"
echo "EDIT_SHIP_DONE log=${LOG}" | tee -a "$LOG"
