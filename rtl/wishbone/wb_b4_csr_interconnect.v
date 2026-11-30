// 32-bit Wishbone B4 Pipelined Interconnect & Tile CSR Bridge (80 MHz / 12.5 ns tuned)
// Registered outputs prevent cross-die setup violations across 1900x2100um Sky130A floorplan
module wb_b4_csr_interconnect #(
    parameter NUM_TILES = 16,
    parameter ADDR_W    = 32,
    parameter DATA_W    = 32
)(
    input  wire                   clk,
    input  wire                   rst_n,

    // Wishbone B4 Pipelined Slave Port (from Host / Master)
    input  wire                   wbs_cyc_i,
    input  wire                   wbs_stb_i,
    input  wire                   wbs_we_i,
    input  wire [ADDR_W-1:0]      wbs_adr_i,
    input  wire [DATA_W-1:0]      wbs_dat_i,
    input  wire [(DATA_W/8)-1:0]  wbs_sel_i,
    output wire                   wbs_stall_o,
    output reg                    wbs_ack_o,
    output reg  [DATA_W-1:0]      wbs_dat_o,

    // Broadcast / Demuxed Control & Telemetry to 4x4 Tile Array
    output reg  [NUM_TILES-1:0]   tile_pulse_en_o,
    output reg  [15:0]            tile_cfg_weight_o,
    input  wire [NUM_TILES-1:0]   tile_busy_i,
    input  wire [31:0]            hbm_status_i,
    input  wire [31:0]            noc_status_i
);

    // Zero-wait pipelined slave (never stalls at 80MHz)
    assign wbs_stall_o = 1'b0;

    wire [3:0] tile_idx = wbs_adr_i[5:2];
    wire [7:0] reg_off  = wbs_adr_i[11:4];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wbs_ack_o         <= 1'b0;
            wbs_dat_o         <= {DATA_W{1'b0}};
            tile_pulse_en_o   <= {NUM_TILES{1'b0}};
            tile_cfg_weight_o <= 16'h3C00; // FP16 1.0 default
        end else begin
            wbs_ack_o <= wbs_cyc_i && wbs_stb_i;

            if (wbs_cyc_i && wbs_stb_i) begin
                if (wbs_we_i) begin
                    case (reg_off)
                        8'h00: tile_pulse_en_o   <= wbs_dat_i[NUM_TILES-1:0];
                        8'h01: tile_cfg_weight_o <= wbs_dat_i[15:0];
                        8'h02: tile_pulse_en_o[tile_idx] <= wbs_dat_i[0];
                        default: ;
                    endcase
                end else begin
                    case (reg_off)
                        8'h00: wbs_dat_o <= {{(32-NUM_TILES){1'b0}}, tile_pulse_en_o};
                        8'h01: wbs_dat_o <= {16'h0000, tile_cfg_weight_o};
                        8'h03: wbs_dat_o <= {{(32-NUM_TILES){1'b0}}, tile_busy_i};
                        8'h04: wbs_dat_o <= hbm_status_i;
                        8'h05: wbs_dat_o <= noc_status_i;
                        default: wbs_dat_o <= 32'h80B4_0404; // ID: 80MHz WB-B4 4x4
                    endcase
                end
            end
        end
    end
endmodule
