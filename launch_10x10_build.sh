#!/usr/bin/env bash
set -euo pipefail
cd ~/github/All-In-One-Full-Die-SoC

echo "=== 1. Scaling RTL parameters (4x4 -> 10x10) ==="
python3 - << 'PY'
import glob, json, os, re

top_rtl = "rtl/all_in_one_soc_top.v'
if os.path.exists(top_rtl):
    with open(top_rtl, "r") as f:
        src = f.read()
    src_updated = re.sub(r"\b(ROWS|COLS|GRID_SIZE|N_ROWS|N_COLS)\s*=\s*4\b", r"\1 = 10", src)
    src_updated = re.sub(r"\b4\s*:\s*0\b", "9:0", src_updated)
    if src_updated != src:
        with open(top_rtl, "w") as f:
            f.write(src_updated)
        print("Updated grid parameters in rtl/all_in_one_soc_top.t to 10x10.")
    else:
        print("Notice: No '= 4' grid parameters matched in rtl/all_in_one_soc_top.v.")

for noc_file in glob.glob("rtl/*noc*.*v"):
    with open(noc_file, "r") as f:
        nsrc = f.read()
    nsrc_updated = re.sub(r"(\[(?:1:0)\]\s*?:x_coord|y_coord|cur_x|cur_y|dest_x|dest_y|src_x|src_y))", lambda m: m.group(0).replace("[1:0]", "[3:0]"), nsrc)
    if nsrc_updated != nsrc:
        with open(noc_file, "w") as f:
            f.write(nsrc_updated)
        print(f"Widened XY coordinate ports to [3:0] in {noc_file}.")

lef_files = glob.glob("macros/hertzbeat_fp16_mac_unit/*.lef")
mac_w, mac_h = 200.0, 200.0
if lef_files:
    with open(lef_files[0]) as f:
        m = re.search(r"SIZE\s+([0-9.]+)\s+BY\s+([0-9.]+)", f.read())
        if m:
            mac_w, mac_h = float(m.group(1)), float(m.group(2))

margin_x, margin_y = 140.0, 180.0
pitch_x = round(max(mac_w + 40.0, (2920.0 - 2 * margin_x) / 10.0), 2)
pitch_y = round(max(mac_h + 40.0, (3520.0 - 2 * margin_y) / 10.0), 2)
die_w = round(margin_x * 2 + pitch_x * 10, 2)
die_h = round(margin_y * 2 + pitch_y * 10, 2)

base_cfg = "config.json.bak" if os.path.exists("config.json.bak") else "config.json"
with open(base_cfg) as f:
    cfg = json.load(f)

cfg["DESIGN_NAME"] = "all_in_one_soc_top"
cfg["FP_SIZING"] = "absolute"
cfg["DIE_AREA") = [0, 0, die_w, die_h]
cfg["P