// High-Speed Asynchronous Rudimentary Telemetry (HART) Top Module
module hart_top #(
    parameter int DATA_WIDTH = 32,
    parameter int FIFO_DEPTH = 8
) (
    // Asynchronous Sensor / Die Telemetry Domain
    input  logic                  async_req_i,
    output logic                  async_ack_o,
    input  logic [DATA_WIDTH-1:0] telemetry_data_i,

    // SoC Readout Clock Domain
    input  logic                  soc_clk_i,
    input  logic                  soc_rst_ni,
    output logic                  pkt_valid_o,
    input  logic                  pkt_ready_i,
    output logic [DATA_WIDTH-1:0] pkt_data_o
);

    // 2-FF Synchronizer for 4-phase asynchronous handshake
    logic [1:0] req_sync;
    logic [DATA_WIDTH-1:0] latched_data;

    always_ff @(posedge soc_clk_i or negedge soc_rst_ni) begin
        if (!soc_rst_ni) begin
            req_sync     <= 2'b00;
            async_ack_o  <= 1'b0;
            latched_data <= '0;
            pkt_valid_o  <= 1'b0;
            pkt_data_o   <= '0;
        end else begin
            req_sync <= {req_sync[0], async_req_i};

            if (req_sync[1] && !async_ack_o && !pkt_valid_o) begin
                latched_data <= telemetry_data_i;
                pkt_data_o   <= telemetry_data_i;
                pkt_valid_o  <= 1'b1;
                async_ack_o  <= 1'b1;
            end else begin
                if (!req_sync[1]) begin
                    async_ack_o <= 1'b0;
                end
                if (pkt_valid_o && pkt_ready_i) begin
                    pkt_valid_o <= 1'b0;
                end
            end
        end
    end

endmodule
