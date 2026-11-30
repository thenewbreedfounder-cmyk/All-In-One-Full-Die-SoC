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
    // Out-and-back-in pulse routing:
    // uo_out[0] & uio_out[0] drive egress_flit_valid OUT;
    // ui_in[0] | uio_in[1] capture the returning pulse BACK IN to host_flit_valid.
    wire pulse_out;
    wire pulse_return_in = ui_in[0] | uio_in[1];
    wire loopback_en     = ui_in[1];

    // 64-bit shift-in deserializer for host_flit_data (6-bit chunks on ui_in[7:2])
    reg [63:0] host_flit_shift;
    reg [3:0]  dest_x_reg;
    reg [3:0]  dest_y_reg;
    reg [3:0]  phoenix_op_reg;

    wire [63:0] egress_flit_data;
    wire        egress_flit_valid;
    wire [63:0] phoenix_summary_out;
    wire [15:0] mac_result_valid_vec;
    wire [31:0] tile0_mac_result;
    wire [31:0] tile48_mac_result;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            host_flit_shift <= 64'd0;
            dest_x_reg      <= 4'd0;
            dest_y_reg      <= 4'd0;
            phoenix_op_reg  <= 4'd0;
        end else if (ena) begin
            host_flit_shift <= {host_flit_shift[57:0], ui_in[7:2]};
            if (pulse_return_in) begin
                dest_x_reg     <= egress_flit_data[3:0];
                dest_y_reg     <= egress_flit_data[7:4];
                phoenix_op_reg <= uio_in[7:4];
            end
        end
    end

    wire        soc_host_valid = loopback_en ? pulse_return_in : ui_in[0];
    wire [63:0] soc_host_data  = loopback_en ? (egress_flit_data ^ host_flit_shift) : host_flit_shift;

    all_in_one_soc_top #(
        .GRID_X(4),
        .GRID_Y(4)
    ) u_soc (
        .clk                  (clk),
        .rst_n                (rst_n & ena),
        .host_dest_x          (dest_x_reg),
        .host_dest_y          (dest_y_reg),
        .host_flit_valid      (soc_host_valid),
        .host_flit_data       (soc_host_data),
        .phoenix_valid_in     (soc_host_valid | uio_in[2]),
        .phoenix_op_sel       (phoenix_op_reg),
        .phoenix_summary_out  (phoenix_summary_out),
        .mac_result_valid_vec (mac_result_valid_vec),
        .tile0_mac_result     (tile0_mac_result),
        .tile48_mac_result    (tile48_mac_result),
        .egress_flit_data     (egress_flit_data),
        .egress_flit_valid    (egress_flit_valid)
    );

    assign pulse_out = egress_flit_valid;

    // Output pin mapping: bit 0 is outgoing pulse, bits [7:1] fold summary/MAC/egress status
    wire [6:0] status_fold = phoenix_summary_out[6:0] ^
                             egress_flit_data[6:0] ^
                             tile0_mac_result[6:0] ^
                             tile48_mac_result[6:0] ^
                             mac_result_valid_vec[6:0];

    assign uo_out  = {status_fold, pulse_out};
    assign uio_out = {status_fold, pulse_out};
    // uio[0] = output pulse (1), uio[1] = return pulse input (0), uio[7:2] = control/status
    assign uio_oe  = 8'b1111_1101;

    wire _unused = &{1'b0, uio_in[0], uio_in[3]};
endmodule
`default_nettype wire
