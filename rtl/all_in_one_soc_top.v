`default_nettype none

module all_in_one_soc_top #(
    parameter integer GRID_X = 7,
    parameter integer GRID_Y = 7,
    parameter integer NUM_TILES = GRID_X * GRID_Y
)(
    input  wire                   clk,
    input  wire                   rst_n,

    // Host / Off-Chip Packet Ingress (into Tile 0)
    input  wire [3:0]             host_dest_x,
    input  wire [3:0]             host_dest_y,
    input  wire                   host_flit_valid,
    input  wire [63:0]            host_flit_data,

    // Dual Phoenix 4x128-bit Supertowers (1,024-bit Total Parallel Compute)
    input  wire                   phoenix_valid_in,
    input  wire [3:0]             phoenix_op_sel,
    output wire [63:0]            phoenix_summary_out,

    // Global 49-Tile Mesh & MAC Telemetry Outputs
    output wire [NUM_TILES-1:0]   mac_result_valid_vec,
    output wire [31:0]            tile0_mac_result,
    output wire [31:0]            tile48_mac_result,
    output wire [63:0]            egress_flit_data,
    output wire                   egress_flit_valid
);

    // -------------------------------------------------------------------------
    // 1. 7x7 (49-Node) Lossless NoC Mesh + 49 Hardened Hertzbeat FP16 MAC Macros
    // -------------------------------------------------------------------------
    wire        node_valid_out [0:NUM_TILES-1];
    wire [2:0]  node_port_out  [0:NUM_TILES-1];
    wire [63:0] node_data_out  [0:NUM_TILES-1];
    wire        coproc_trig    [0:NUM_TILES-1];
    wire [31:0] mac_res        [0:NUM_TILES-1];

    genvar gx, gy;
    generate
        for (gy = 0; gy < GRID_Y; gy = gy + 1) begin : gen_row
            for (gx = 0; gx < GRID_X; gx = gx + 1) begin : gen_col
                localparam integer IDX = gy * GRID_X + gx;

                wire        in_v = (IDX == 0) ? host_flit_valid : node_valid_out[IDX - 1];
                wire [63:0] in_d = (IDX == 0) ? host_flit_data  : node_data_out[IDX - 1];
                wire [3:0]  dx   = (IDX == 0) ? host_dest_x     : node_data_out[IDX - 1][3:0];
                wire [3:0]  dy   = (IDX == 0) ? host_dest_y     : node_data_out[IDX - 1][7:4];

                noc_router_node #(
                    .COORD_WIDTH (4),
                    .FLIT_WIDTH  (64)
                ) u_noc_node (
                    .clk              (clk),
                    .rst_n            (rst_n),
                    .router_x         (gx[3:0]),
                    .router_y         (gy[3:0]),
                    .dest_x           (dx),
                    .dest_y           (dy),
                    .flit_valid_in    (in_v),
                    .flit_data_in     (in_d),
                    .flit_valid_out   (node_valid_out[IDX]),
                    .route_port_out   (node_port_out[IDX]),
                    .flit_data_out    (node_data_out[IDX]),
                    .coproc_local_trig(coproc_trig[IDX])
                );

                // Hardened 320x320 um SkyWater 130nm Hertzbeat FP16 MAC (with Bounce-Back)
                hertzbeat_fp16_mac_unit u_hertzbeat_mac (
                    .clk          (clk),
                    .rst_n        (rst_n),
                    .in_valid     (coproc_trig[IDX]),
                    .a_fp16       (node_data_out[IDX][15:0]),
                    .b_fp16       (node_data_out[IDX][31:16]),
                    .c_fp32       (node_data_out[IDX][63:32]),
                    .result_fp32  (mac_res[IDX]),
                    .result_valid (mac_result_valid_vec[IDX])
                );
            end
        end
    endgenerate

    assign tile0_mac_result  = mac_res;
    assign tile48_mac_result = mac_res[NUM_TILES-1];
    assign egress_flit_data  = node_data_out[NUM_TILES-1];
    assign egress_flit_valid = node_valid_out[NUM_TILES-1];

    // -------------------------------------------------------------------------
    // 2. Dual Phoenix 4x128-Bit Supertowers (8 x 128-Bit = 1,024-Bit Total Width)
    // -------------------------------------------------------------------------
    wire [1567:0] mac_bank_flat = {
        mac_res[48], mac_res[47], mac_res[46], mac_res[45], mac_res[44], mac_res[43], mac_res[42],
        mac_res[41], mac_res[40], mac_res[39], mac_res[38], mac_res[37], mac_res[36], mac_res[35],
        mac_res[34], mac_res[33], mac_res[32], mac_res[31], mac_res[30], mac_res[29], mac_res[28],
        mac_res[27], mac_res[26], mac_res[25], mac_res[24], mac_res[23], mac_res[22], mac_res[21],
        mac_res[20], mac_res[19], mac_res[18], mac_res[17], mac_res[16], mac_res[15], mac_res[14],
        mac_res[13], mac_res[12], mac_res[11], mac_res[10], mac_res,  mac_res,  mac_res,
        mac_res,  mac_res,  mac_res,  mac_res,  mac_res,  mac_res,  mac_res
    };

    wire [8191:0] phoenix_bus_a = {5{mac_bank_flat}, mac_bank_flat[351:0]};
    wire [8191:0] phoenix_bus_b = {~mac_bank_flat[351:0], 5{~mac_bank_flat}};
    wire [2047:0] phoenix_out_a;
    wire [2047:0] phoenix_out_b;

    phoenix_512bit_supertower u_phoenix_supertower_0 (
        .clk              (clk),
        .rst_n            (rst_n),
        .central_in_valid (phoenix_valid_in),
        .op_sel           (phoenix_op_sel),
        .central_hbm_in   (phoenix_bus_a),
        .quad_core_out    (phoenix_out_a)
    );

    phoenix_512bit_supertower u_phoenix_supertower_1 (
        .clk              (clk),
        .rst_n            (rst_n),
        .central_in_valid (phoenix_valid_in),
        .op_sel           (phoenix_op_sel),
        .central_hbm_in   (phoenix_bus_b),
        .quad_core_out    (phoenix_out_b)
    );

    assign phoenix_summary_out = phoenix_out_a[63:0]    ^ phoenix_out_a[1087:1024] ^
                                 phoenix_out_b[575:512] ^ phoenix_out_b[1599:1536];

endmodule
`default_nettype wire
