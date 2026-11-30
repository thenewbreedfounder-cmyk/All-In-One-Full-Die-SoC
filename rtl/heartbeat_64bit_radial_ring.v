`default_nettype none

// 64-Bit Radial Concentric Ring ("The Heartbeat"):
// - Central HBM4 Core: 16 channels x 64-bit pseudo-channels (1024-bit aggregate)
// - 32 Mid-Ring nodes + 32 Outer-Ring nodes (32 + 32 = 64-bit concentric rings)
// - Central IN & OUT portal + concentric ring pulse reservoir
module heartbeat_64bit_radial_ring (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        central_in_valid,
    input  wire [63:0] central_in_data,
    input  wire        bleed_en,
    input  wire [3:0]  bleed_rate,
    output wire        central_out_valid,
    output wire [63:0] central_out_data,
    output wire [7:0]  ring_charge_level
);
    // 1. Central HBM4 Core: 16 channels x 64-bit = 1024-bit state
    reg [63:0] hbm4_ch [0:15];
    reg [31:0] mid_ring;
    reg [31:0] outer_ring;
    reg [7:0]  ring_reservoir;
    reg [3:0]  bleed_cnt;

    // 2-way radial fan-out from 16 HBM4 64-bit channels to 32 mid-ring nodes
    wire [31:0] radial_fanout;
    genvar p;
    generate
        for (p = 0; p < 16; p = p + 1) begin : gen_hbm4_fanout
            assign radial_fanout[2*p]   = ^hbm4_ch[p][31:0];
            assign radial_fanout[2*p+1] = ^hbm4_ch[p][63:32];
        end
    endgenerate

    wire [63:0] hbm4_channel_fold = hbm4_ch[0]  ^ hbm4_ch[1]  ^ hbm4_ch[2]  ^ hbm4_ch[3]  ^
                                    hbm4_ch[4]  ^ hbm4_ch[5]  ^ hbm4_ch[6]  ^ hbm4_ch[7]  ^
                                    hbm4_ch[8]  ^ hbm4_ch[9]  ^ hbm4_ch[10] ^ hbm4_ch[11] ^
                                    hbm4_ch[12] ^ hbm4_ch[13] ^ hbm4_ch[14] ^ hbm4_ch[15];

    wire bleed_pulse = bleed_en && (ring_reservoir > 8'd0) && (bleed_cnt >= bleed_rate);
    wire ring_active = (|mid_ring) | (|outer_ring);

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < 16; i = i + 1)
                hbm4_ch[i] <= 64'd0;
            mid_ring       <= 32'd0;
            outer_ring     <= 32'd0;
            ring_reservoir <= 8'd0;
            bleed_cnt      <= 4'd0;
        end else begin
            // Update 16 x 64-bit HBM4 channels from Central IN or bleed-back reservoir
            if (central_in_valid) begin
                for (i = 0; i < 16; i = i + 1)
                    hbm4_ch[i] <= {hbm4_ch[i][59:0], hbm4_ch[i][63:60]} ^
                                  central_in_data ^
                                  {32'd0, mid_ring};
            end else if (bleed_pulse) begin
                for (i = 0; i < 16; i = i + 1)
                    hbm4_ch[i] <= hbm4_ch[i] ^ {outer_ring, mid_ring};
            end

            // 32 Mid Ring: clockwise rotation + radial HBM4 fan-out & Outer Ring exchange
            mid_ring <= {mid_ring[30:0], mid_ring[31]} ^
                        radial_fanout ^
                        (central_in_valid ? central_in_data[31:0] : outer_ring);

            // 32 Outer Ring: counter-clockwise rotation + radial exchange with 32 Mid Ring
            outer_ring <= {outer_ring[0], outer_ring[31:1]} ^
                          mid_ring ^
                          (central_in_valid ? central_in_data[63:32] : 32'd0);

            // Concentric ring reservoir: stores unrouted pulses and bleeds back into HBM4
            case ({ring_active | central_in_valid, bleed_pulse})
                2'b10: if (ring_reservoir < 8'hFF) ring_reservoir <= ring_reservoir + 8'd1;
                2'b01: ring_reservoir <= ring_reservoir - 8'd1;
                default: ring_reservoir <= ring_reservoir;
            endcase

            if (ring_reservoir > 8'd0)
                bleed_cnt <= bleed_pulse ? 4'd0 : (bleed_cnt + 4'd1);
            else
                bleed_cnt <= 4'd0;
        end
    end

    // Central OUT combines 32-outer + 32-mid = 64-bit Heartbeat word folded with HBM4 channels
    assign central_out_data  = {outer_ring, mid_ring} ^ hbm4_channel_fold;
    assign central_out_valid = ring_active | bleed_pulse;
    assign ring_charge_level = ring_reservoir;
endmodule
`default_nettype wire
