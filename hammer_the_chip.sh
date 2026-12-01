#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

if ! command -v iverilog >/dev/null 2>&1 || ! command -v vvp >/dev/null 2>&1; then
  echo "iverilog or vvp not found in Termux."
  exit 1
fi

WORK_DIR="${TMPDIR:-$HOME/.tmp}/hart_chip_hammer"
mkdir -p "$WORK_DIR"

echo "=== Scanning rtl/ for modules and missing instantiations ==="
iverilog -g2012 -I rtl -o "$WORK_DIR/raw_check.vvp" rtl/*.v rtl/*.sv 2>"$WORK_DIR/raw_err.log" || true
cat "$WORK_DIR/raw_err.log"

MISSING_MODS="$(grep -oE "Unknown module type: [a-zA-Z0-9_]+" "$WORK_DIR/raw_err.log" | awk '{print $4}' | sort -u || true)"

cat << 'STUBHEAD' > "$WORK_DIR/temp_test_stubs.sv"
`timescale 1ns/1ps
// Temporary test-only blackbox stubs in $TMPDIR so the chip can elaborate in vvp without altering rtl/
STUBHEAD

for m in $MISSING_MODS; do
  case "$m" in
    cache_bank_64)
      cat << 'EOM' >> "$WORK_DIR/temp_test_stubs.sv"
module cache_bank_64 #(parameter ID = 0, DEPTH = 64, WIDTH = 64) (
  input  wire              clk,
  input  wire              rst_n,
  input  wire              we,
  input  wire              re,
  input  wire [63:0]       addr,
  input  wire [WIDTH-1:0]  wdata,
  output reg  [WIDTH-1:0]  rdata,
  output reg               ready
);
  reg [WIDTH-1:0] mem [0:255];
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ready <= 1'b0;
      rdata <= {WIDTH{1'b0}};
    end else begin
      ready <= 1'b1;
      if (we) mem[addr[7:0]] <= wdata;
      if (re) rdata <= mem[addr[7:0]];
    end
  end
endmodule
EOM
      ;;
    phoenix_hbm_omni_4bit)
      cat << 'EOM' >> "$WORK_DIR/temp_test_stubs.sv"
module phoenix_hbm_omni_4bit #(parameter ID = 0) (
  input  wire       clk,
  input  wire       rst_n,
  input  wire [3:0] data_in,
  input  wire       valid_in,
  output reg  [3:0] data_out,
  output reg        valid_out,
  output wire       ready_out
);
  assign ready_out = rst_n;
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      data_out  <= 4'b0000;
      valid_out <= 1'b0;
    end else begin
      data_out  <= data_in;
      valid_out <= valid_in;
    end
  end
endmodule
EOM
      ;;
    *)
      cat << EOM >> "$WORK_DIR/temp_test_stubs.sv"
module ${m} #(parameter integer NODE_X = 0, parameter integer NODE_Y = 0) (
  input  wire        clk,
  input  wire        rst_n,
  input  wire [63:0] din,
  input  wire        valid_in,
  output reg  [63:0] dout,
  output reg         valid_out
);
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      dout
cd ~/github/All-In-One-Full-Die-SoC && cat << 'EOF' > show_actual_rtl.sh
#!/usr/bin/env bash
set -euo pipefail
cd "$HOME/github/All-In-One-Full-Die-SoC"

echo "=== All files in rtl/ ==="
ls -la rtl/

echo ""
echo "=== Module headers in rtl/ ==="
grep -rnE "^[[:space:]]*(module|parameter|localparam)" rtl/ || true

echo ""
echo "=== rtl/next_best_chip_top.v ==="
nl -ba rtl/next_best_chip_top.v || true

echo ""
echo "=== rtl/tt_um_newbreed_all_in_one_soc.v ==="
nl -ba rtl/tt_um_newbreed_all_in_one_soc.v || true
