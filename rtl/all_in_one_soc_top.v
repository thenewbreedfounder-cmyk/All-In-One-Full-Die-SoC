`default_nettype none

module all_in_one_soc_top #(
    parameter integer GRID_X = 10,
    parameter integer GRID_Y = 10,
    parameter integer NUM_TILES = GRID_X * GRID_Y
)(
    input  wire                   clk,
    input  wire                   rst_n,
    input  wire [3:0]             host_dest_x,
    input  wire [3:0]             host_dest_y,
    input  wire                   host_flit_valid,
    input  wire [63:0]            host_flit_data,
    input  wire                   phoenix_valid_in,
    input  wire [3:0]             phoenix_op_sel,
    output wire [63:0]            phoenix_summary_out,
    output wire [NUM_TILES-1:0]   mac_result_valid_vec,
    output wire [31:0]            tile0_mac_result,
    output wire [31:0]            tile48_mac_result,
    output wire [63:0]            egress_flit_data,
    output wire                   egress_flit_valid
);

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

    assign tile0_mac_result  = mac_res[0];
    assign tile48_mac_result = mac_res[NUM_TILES-1];
    assign egress_flit_data  = node_data_out[NUM_TILES-1];
    assign egress_flit_valid = node_valid_out[NUM_TILES-1];

    wire [NUM_TILES*32-1:0] mac_sub_bank; genvar m; generate for (m = 0; m < NUM_TILES; m = m + 1) begin : gen_mac_pack assign mac_sub_bank[m*32 +: 32] = mac_res[m]; end endgenerate wire [1567:0] mac_bank_flat = {{3{mac_sub_bank}}, mac_sub_bank[31:0]};
    wire [8191:0] phoenix_bus_a = {{5{mac_bank_flat}}, mac_bank_flat[351:0]};
    wire [8191:0] phoenix_bus_b = {~mac_bank_flat[351:0], {5{(~mac_bank_flat)}}};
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

endmodule
`default_nettype wire
