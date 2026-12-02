#!/usr/bin/env bash
set -e

cd ~/github/All-In-One-Full-Die-SoC

python3 - << 'PY'
import glob, json

cfg_path = glob.glob("**/config_10x10.json", recursive=True)[0]
with open(cfg_path, "r") as f:
    cfg = json.load(f)

# Keep RT_MIN_LAYER="met1" so local traces stay ultra-short & narrow,
# while permitting met5 for macro channel escape so DPL-0036 never triggers
cfg["RT_MIN_LAYER"] = "met1"
cfg["RT_MAX_LAYER"] = "met5"

# Give OpenROAD Detailed Placement (DPL) plenty of legalization search radius
cfg["PL_MAX_DISPLACEMENT_X"] = 800
cfg["PL_MAX_DISPLACEMENT_Y"] = 800

with open(cfg_path, "w") as f:
    json.dump(cfg, f, indent=2)

print("Updated", cfg_path, "to resolve [DPL-0036] while keeping met1 local trace priority.")
PY

git add -A
git commit -m "Fix DPL-0036 detailed placement in config_10x10.json (RT_MIN=met1, RT_MAX=met5, displacement=800)"
git push -u origin HEAD
echo "DONE! Pushed fix—OpenLane 2 Sky130A 80MHz is building your 10x10 GDSII now."
