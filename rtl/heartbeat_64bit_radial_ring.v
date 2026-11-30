`default_nettype none

// 64-Bit Radial Concentric Ring ("The Heartbeat"):
// - Central 4-bit HBM Pool x16 (64-bit aggregate) with 2-in omnidirectional fan-out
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
    // 1. Central HBM Pool x16 (16 x 4-bit = 64-bit state)
    reg [3:0] hbm_pool [0:15];
    reg [31:0] mid_ring;
    reg [31:0] outer_ring;
    reg [7:0]  ring_reservoir;
    reg [3:0]  bleed_cnt;

    wire [63:0] hbm_flat = {
        hbm_pool[15], hbm_pool[14], hbm_pool[13], hbm_pool[12],
        hbm_pool[11], hbm_pool[10], hbm_pool[9],  hbm_pool[8],
        hbm_pool[7],  hbm_pool[6],  hbm_pool[5],  hbm_pool[4],
        hbm_pool[3],  hbm_pool[2],  hbm_pool[1],  hbm_pool[0]
    };

    // 2-in omnidirectional fan-out from 16 central HBM ports to 32 mid-ring nodes
    wire [31:0] radial_fanout;
    genvar p;
    generate
        for (p = 0; p < 16; p = p + 1) begin : gen_hbm_fanout
            assign radial_fanout[2*p]   = ^hbm_pool[p];
            assign radial_fanout[2*p+1] = ^hbm_pool[(p + 1) & 4'hF];
        end
    endgenerate

    wire bleed_pulse = bleed_en && (ring_reservoir > 8'd0) && (bleed_cnt >= bleed_rate);
    wire ring_active = (|mid_ring) | (|outer_ring);

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < 16; i = i + 1)
                hbm_pool[i] <= 4'd0;
            mid_ring       <= 32'd0;
            outer_ring     <= 32'd0;
            ring_reservoir <= 8'd0;
            bleed_cnt      <= 4'd0;
        end else begin
            // Load central HBM x16 pool from Central IN or bleed-back reservoir
            if (central_in_valid) begin
                for (i = 0; i < 16; i = i + 1)
                    hbm_pool[i] <= central_in_data[i*4 +: 4] ^ mid_ring[i*2 +: 2];
            end else if (bleed_pulse) begin
                for (i = 0; i < 16; i = i + 1)
                    hbm_pool[i] <= hbm_pool[i] ^ {outer_ring[i*2 +: 2], mid_ring[i*2 +: 2]};
            end

            // 32 Mid Ring: rotates clockwise + exchanges radially with HBM fan-out & Outer Ring
            mid_ring <= {mid_ring[30:0], mid_ring[31]} ^
                        radial_fanout ^
                        (central_in_valid ? central_in_data[31:0] : outer_ring);

            // 32 Outer Ring: rotates counter-clockwise + exchanges radially with 32 Mid Ring
            outer_ring <= {outer_ring[0], outer_ring[31:1]} ^
                          mid_ring ^
                          (central_in_valid ? central_in_data[63:32] : 32'd0);

            // Concentric red ring reservoir: stores circulating pulses, bleeds slowly back into HBM pool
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

    // Central OUT combines 32-outer + 32-mid = 64-bit Heartbeat word
    assign central_out_data  = {outer_ring, mid_ring} ^ hbm_flat;
    assign central_out_valid = ring_active | bleed_pulse;
    assign ring_charge_level = ring_reservoir;
endmodule
`default_nettype wire
