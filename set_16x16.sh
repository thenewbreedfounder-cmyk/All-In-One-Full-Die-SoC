#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

python3 - << 'PYEOF'
from pathlib import Path
import re

for p in Path("rtl").rglob("*"):
    if p.is_file() and p.suffix in (".v", ".sv", ".vh", ".svh"):
        orig = p.read_text()
        updated = re.sub(r"\b(GRID_X\s*=\s*)10\b", r"\g<1>9", orig)
        updated = re.sub(r"\b(GRID_Y\s*=\s*)10\b", r"\g<1>9", updated)
        if updated != orig:
            p.write_text(updated)
            print(f"Updated {p}")
PYEOF

grep -rnE "GRID_X|GRID_Y" rtl/ || true
git add rtl/
git commit -m "Set grid dimensions to 16x16 (256 tiles)" || true
git push

sleep 5
./finish_check.sh
