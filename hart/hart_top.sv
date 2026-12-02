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
