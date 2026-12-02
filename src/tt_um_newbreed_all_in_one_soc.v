`default_nettype none

module tt_um_newbreed_all_in_one_soc (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire ext_pulse_in    = ui_in[0] | uio_in[1];
    wire bleed_en        = ui_in[1];
    wire [3:0] bleed_div = ui_in[5:2];

    reg [63:0] central_in_shift;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            central_in_shift <= 64'd0;
        else if (ena)
            central_in_shift <= {central_in_shift[61:0], ui_in[7:6]};
    end

    wire        central_out_valid;
    wire [63:0] central_out_data;
    wire [7:0]  ring_charge_level;

    heartbeat_64bit_radial_ring u_heartbeat_ring (
        .clk               (clk),
        .rst_n             (rst_n & ena),
        .central_in_valid  (ext_pulse_in),
        .central_in_data   (central_in_shift ^ {8{uio_in}}),
        .bleed_en          (bleed_en),
        .bleed_rate        (bleed_div),
        .central_out_valid (central_out_valid),
        .central_out_data  (central_out_data),
        .ring_charge_level (ring_charge_level)
    );

    
    // Full 64-Bit Shared Central Bus -> HART Infinity Loop (Zero Bus Shrinking, Local Abutment)
    wire        hart_async_ack;
    wire        hart_pkt_valid;
    wire [63:0] hart_pkt_data;

    hart_top #(
        .DATA_WIDTH(64)
    ) u_hart_infinity_loop (
        .async_req_i       (central_out_valid),
        .async_ack_o       (hart_async_ack),
        .async_telemetry_i (central_out_data),
        .soc_clk_i         (clk),
        .soc_rst_ni        (rst_n & ena),
        .pkt_valid_o       (hart_pkt_valid),
        .pkt_ready_i       (uio_in[0] | 1'b1),
        .pkt_data_o        (hart_pkt_data)
    );

    wire [6:0] hart_fold = hart_pkt_data[6:0] ^ hart_pkt_data[63:57] ^ {6'b0, hart_async_ack};

    wire [6:0] ring_fold = central_out_data[6:0] ^
                           central_out_data[38:32] ^
                           ring_charge_level[6:0] ^ hart_fold;

    assign uo_out  = {ring_fold, central_out_valid};
    assign uio_out = {ring_charge_level[7:1], central_out_valid};
    assign uio_oe  = 8'b1111_1101;

    wire _unused = &{1'b0, hart_pkt_valid};
endmodule
`default_nettype wire
