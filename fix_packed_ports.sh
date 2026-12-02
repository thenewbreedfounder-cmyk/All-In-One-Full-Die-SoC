#!/usr/bin/env bash
set -e

cd ~/github/All-In-One-Full-Die-SoC

echo "=== 1. Updating hart_diamond_router.sv to Pure Packed Vectors (Yosys/OpenLane/Icarus Compatible) ==="
cat << 'NODE' > hart/hart_diamond_router.sv
// Power-Optimized Asynchronous 4-Port Diamond Router (Packed Vectors, Full 64-Bit Width)
module hart_diamond_router #(
    parameter integer DATA_WIDTH = 64
) (
    input  wire                    clk_i,
    input  wire                    rst_ni,
    // 4 Diagonal Ports: [0]=NW, [1]=NE, [2]=SW, [3]=SE
    input  wire [3:0]              port_valid_i,
    output reg  [3:0]              port_ready_o,
    input  wire [4*DATA_WIDTH-1:0] port_data_i,

    output reg  [3:0]              port_valid_o,
    input  wire [3:0]              port_ready_i,
    output reg  [4*DATA_WIDTH-1:0] port_data_o
);

    wire [DATA_WIDTH-1:0] p_in_0 = port_data_i[0*DATA_WIDTH +: DATA_WIDTH];
    wire [DATA_WIDTH-1:0] p_in_1 = port_data_i[1*DATA_WIDTH +: DATA_WIDTH];
    wire [DATA_WIDTH-1:0] p_in_2 = port_data_i[2*DATA_WIDTH +: DATA_WIDTH];
    wire [DATA_WIDTH-1:0] p_in_3 = port_data_i[3*DATA_WIDTH +: DATA_WIDTH];

    reg [DATA_WIDTH-1:0] p_out_0;
    reg [DATA_WIDTH-1:0] p_out_1;
    reg [DATA_WIDTH-1:0] p_out_2;
    reg [DATA_WIDTH-1:0] p_out_3;

    // Operand-isolated diagonal crossover: outputs only toggle when valid & ready
    always @(*) begin
        port_valid_o = 4'b0000;
        port_ready_o = 4'b0000;
        p_out_0      = {DATA_WIDTH{1'b0}};
        p_out_1      = {DATA_WIDTH{1'b0}};
        p_out_2      = {DATA_WIDTH{1'b0}};
        p_out_3      = {DATA_WIDTH{1'b0}};

        // NW(0) <-> SE(3)
        if (port_valid_i[0] && port_ready_i[3]) begin
            port_valid_o[3] = 1'b1;
            p_out_3         = p_in_0;
            port_ready_o[0] = 1'b1;
        end
        if (port_valid_i[3] && port_ready_i[0]) begin
            port_valid_o[0] = 1'b1;
            p_out_0         = p_in_3;
            port_ready_o[3] = 1'b1;
        end

        // NE(1) <-> SW(2)
        if (port_valid_i[1] && port_ready_i[2]) begin
            port_valid_o[2] = 1'b1;
            p_out_2         = p_in_1;
            port_ready_o[1] = 1'b1;
        end
        if (port_valid_i[2] && port_ready_i[1]) begin
            port_valid_o[1] = 1'b1;
            p_out_1         = p_in_2;
            port_ready_o[2] = 1'b1;
        end

        port_data_o = {p_out_3, p_out_2, p_out_1, p_out_0};
    end

    // Keep clk_i/rst_ni cleanly referenced for CDC lint parity
    wire _unused_router = &{1'b0, clk_i, rst_ni};

endmodule
NODE

echo "=== 2. Updating hart_top.sv to Match Packed Port Interface ==="
cat << 'TOP' > hart/hart_top.sv
// Power & Wirelength-Optimized HART Infinity Loop Top (Full Unshrunk 64-Bit Width)
module hart_top #(
    parameter integer DATA_WIDTH = 64
) (
    // Asynchronous Shared Radial Ring Central Bus Interface
    input  wire                  async_req_i,
    output reg                   async_ack_o,
    input  wire [DATA_WIDTH-1:0] async_telemetry_i,

    // SoC Readout Interface
    input  wire                  soc_clk_i,
    input  wire                  soc_rst_ni,
    output wire                  pkt_valid_o,
    input  wire                  pkt_ready_i,
    output wire [DATA_WIDTH-1:0] pkt_data_o
);

    // 3-Stage Cross-Coupled Asynchronous Synchronizer Bridge (Zero-Glitch Capture)
    reg [2:0]            req_pipe;
    reg [DATA_WIDTH-1:0] bridge_data;
    reg                  bridge_valid;
    wire                 bridge_ready;

    wire capture_en = req_pipe[2] && !async_ack_o && !bridge_valid;

    always @(posedge soc_clk_i or negedge soc_rst_ni) begin
        if (!soc_rst_ni) begin
            req_pipe     <= 3'b000;
            async_ack_o  <= 1'b0;
            bridge_data  <= {DATA_WIDTH{1'b0}};
            bridge_valid <= 1'b0;
        end else begin
            req_pipe <= {req_pipe[1:0], async_req_i};

            if (capture_en) begin
                bridge_data  <= async_telemetry_i;
                bridge_valid <= 1'b1;
                async_ack_o  <= 1'b1;
            end else begin
                if (!req_pipe[2]) begin
                    async_ack_o <= 1'b0;
                end
                if (bridge_valid && bridge_ready) begin
                    bridge_valid <= 1'b0;
                end
            end
        end
    end

    // Central Diamond Crossover Router (Infinity Loop Waist)
    wire [3:0]              hub_valid_i;
    wire [3:0]              hub_ready_o;
    wire [4*DATA_WIDTH-1:0] hub_data_i;
    wire [3:0]              hub_valid_o;
    wire [3:0]              hub_ready_i;
    wire [4*DATA_WIDTH-1:0] hub_data_o;

    assign hub_valid_i  = {3'b000, bridge_valid};
    assign bridge_ready = hub_ready_o[0];
    assign hub_data_i   = {{(3*DATA_WIDTH){1'b0}}, bridge_data};

    assign hub_ready_i  = {pkt_ready_i, 3'b111};
    assign pkt_valid_o  = hub_valid_o[3];
    assign pkt_data_o   = hub_data_o[3*DATA_WIDTH +: DATA_WIDTH];

    hart_diamond_router #(
        .DATA_WIDTH(DATA_WIDTH)
    ) u_central_hub (
        .clk_i        (soc_clk_i),
        .rst_ni       (soc_rst_ni),
        .port_valid_i (hub_valid_i),
        .port_ready_o (hub_ready_o),
        .port_data_i  (hub_data_i),
        .port_valid_o (hub_valid_o),
        .port_ready_i (hub_ready_i),
        .port_data_o  (hub_data_o)
    );

endmodule
TOP

echo "=== 3. Running Local Pre-Flight Elaboration & Pushing to GitHub ==="
./audit_and_finalize_soc.sh
