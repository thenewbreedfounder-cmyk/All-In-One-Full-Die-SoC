#!/usr/bin/env bash
set -e

cd ~/github/All-In-One-Full-Die-SoC

echo "=== 1. Setting GRID_X=10, GRID_Y=10 & Wiring 64-Bit HART Infinity Loop in rtl/all_in_one_soc_top.v ==="
python3 - << 'PY'
with open("rtl/all_in_one_soc_top.v", "r") as f:
    src = f.read()

# Scale 9x9 -> 10x10 (100 tiles) matching config_10x10.json macro placement
src = src.replace("parameter integer GRID_X = 9,", "parameter integer GRID_X = 10,")
src = src.replace("parameter integer GRID_Y = 9,", "parameter integer GRID_Y = 10,")

# Wire full 64-bit HART Infinity Loop onto the shared central egress bus (zero bus shrinking)
if "u_hart_infinity_loop" not in src:
    hart_inst = """
    // Full 64-Bit HART Infinity Loop on Shared Central Egress Bus (Zero Bus Shrinking)
    wire        hart_async_ack;
    wire        hart_pkt_valid;
    wire [63:0] hart_pkt_data;

    hart_top #(
        .DATA_WIDTH(64)
    ) u_hart_infinity_loop (
        .async_req_i       (egress_flit_valid),
        .async_ack_o       (hart_async_ack),
        .async_telemetry_i (egress_flit_data),
        .soc_clk_i         (clk),
        .soc_rst_ni        (rst_n),
        .pkt_valid_o       (hart_pkt_valid),
        .pkt_ready_i       (1'b1),
        .pkt_data_o        (hart_pkt_data)
    );

    wire _unused_hart = &{1'b0, hart_async_ack, hart_pkt_valid, hart_pkt_data};
"""
    src = src.replace("endmodule", hart_inst + "\nendmodule")

with open("rtl/all_in_one_soc_top.v", "w") as f:
    f.write(src)
print("Updated rtl/all_in_one_soc_top.v to 10x10 (100 tiles) + 64-bit HART Infinity Loop.")
PY

echo "=== 2. Adding HART RTL & Minimal Trace Routing to config_10x10.json ==="
python3 - << 'PY'
import glob, json

cfg_path = glob.glob("**/config_10x10.json", recursive=True)[0]
with open(cfg_path, "r") as f:
    cfg = json.load(f)

vfiles = cfg.get("VERILOG_FILES", [])
for rel in ["dir::hart/hart_diamond_router.sv", "dir::hart/hart_top.sv"]:
    if rel not in vfiles:
        vfiles.insert(0, rel)
cfg["VERILOG_FILES"] = vfiles

# Shortest, narrowest lower metal layers (met1-met3) for minimum wire capacitance & power
cfg["RT_MIN_LAYER"] = "met1"
cfg["RT_MAX_LAYER"] = "met3"

with open(cfg_path, "w") as f:
    json.dump(cfg, f, indent=2)
print("Updated", cfg_path, "with HART RTL and met1-met3 low-power trace routing.")
PY

echo "=== 3. Committing & Pushing 10x10 + 64-Bit HART Infinity Loop to GitHub ==="
git add -A
git commit -m "Set all_in_one_soc_top to 10x10 (100 tiles) and wire 64-bit HART Infinity Loop into config_10x10.json"
git push -u origin HEAD
echo "DONE! Watch OpenLane 2 Cloud ASIC Build (Sky130A 80MHz) build your 10x10 GDSII layout!"
