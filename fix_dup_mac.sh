#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

python3 - << 'PYEOF'
from pathlib import Path
import re

p = Path("tb/sim_hertzbeat_mac.v")
if p.exists():
    text = p.read_text()
    cleaned = re.sub(
        r"(?s)\bmodule\s+hertzbeat_fp16_mac_unit\b.*?\bendmodule\b[ \t]*\r?\n?",
        "",
        text,
    )
    p.write_text(cleaned)
