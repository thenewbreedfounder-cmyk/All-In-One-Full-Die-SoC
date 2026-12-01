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

    wire [6:0] ring_fold = central_out_data[6:0] ^
                           central_out_data[38:32] ^
                           ring_charge_level[6:0];

    assign uo_out  = {ring_fold, central_out_valid};
    assign uio_out = {ring_charge_level[7:1], central_out_valid};
    assign uio_oe  = 8'b1111_1101;

    wire _unused = &{1'b0, uio_in[0]};
endmodule
`default_nettype wire
