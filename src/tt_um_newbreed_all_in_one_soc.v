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
    // Out-and-back-in pulse routing + Capacitor/Resistor Bank Reservoir:
    // Outgoing pulses charge cap_bank_charge; bleed_div slowly feeds charge back in.
    wire pulse_out;
    wire ext_pulse_in  = ui_in[0] | uio_in[1];
    wire cap_mode_en   = ui_in[1];
    wire [3:0] bleed_rate = ui_in[5:2]; // Resistor bank bleed divider setting

    reg [7:0]  cap_bank_charge; // Capacitor bank charge level (0..255)
    reg [7:0]  bleed_counter;   // Resistor bleed timer
    reg [63:0] host_flit_shift;
    reg [63:0] lat_egress_data;
    reg [3:0]  dest_x_reg;
    reg [3:0]  dest_y_reg;
    reg [3:0]  phoenix_op_reg;

    wire [63:0] egress_flit_data;
    wire        egress_flit_valid;
    wire [63:0] phoenix_summary_out;
    wire [15:0] mac_result_valid_vec;
    wire [31:0] tile0_mac_result;
    wire [31:0] tile48_mac_result;

    wire bleed_tick = (cap_bank_charge > 8'd0) && (bleed_counter >= {4'd0, bleed_rate});

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cap_bank_charge <= 8'd0;
            bleed_counter   <= 8'd0;
            host_flit_shift <= 64'd0;
            lat_egress_data <= 64'd0;
            dest_x_reg      <= 4'd0;
            dest_y_reg      <= 4'd0;
            phoenix_op_reg  <= 4'd0;
        end else if (ena) begin
            host_flit_shift <= {host_flit_shift[61:0], ui_in[7:6]};

            if (egress_flit_valid)
                lat_egress_data <= egress_flit_data;

            // Capacitor bank charge/discharge balance (pulse in vs slow bleed out)
            case ({egress_flit_valid | ext_pulse_in, bleed_tick})
                2'b10: if (cap_bank_charge < 8'hFF) cap_bank_charge <= cap_bank_charge + 8'd1;
                2'b01: cap_bank_charge <= cap_bank_charge - 8'd1;
                default: cap_bank_charge <= cap_bank_charge;
            endcase

            if (cap_bank_charge > 8'd0) begin
                if (bleed_tick) begin
                    bleed_counter  <= 8'd0;
                    dest_x_reg     <= lat_egress_data[3:0] ^ cap_bank_charge[3:0];
                    dest_y_reg     <= lat_egress_data[7:4] ^ cap_bank_charge[7:4];
                    phoenix_op_reg <= uio_in[7:4];
                end else begin
                    bleed_counter <= bleed_counter + 8'd1;
                end
            end else begin
                bleed_counter <= 8'd0;
            end
        end
    end

    wire        soc_host_valid = cap_mode_en ? (bleed_tick | ext_pulse_in) : ext_pulse_in;
    wire [63:0] soc_host_data  = cap_mode_en ? (lat_egress_data ^ {8{cap_bank_charge}} ^ host_flit_shift) : host_flit_shift;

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

    assign pulse_out = egress_flit_valid | bleed_tick;

    // Expose cap_bank_charge[6:0] + folded telemetry on upper 7 bits
    wire [6:0] bank_telemetry = cap_bank_charge[6:0] ^
                                phoenix_summary_out[6:0] ^
                                tile0_mac_result[6:0] ^
                                mac_result_valid_vec[6:0];

    assign uo_out  = {bank_telemetry, pulse_out};
    assign uio_out = {cap_bank_charge[7:1], pulse_out};
    // uio[0] = pulse_out (1), uio[1] = external return input (0), uio[7:2] = bank level/status
    assign uio_oe  = 8'b1111_1101;

    wire _unused = &{1'b0, uio_in[0], uio_in[3], tile48_mac_result[31:0]};
endmodule
`default_nettype wire
