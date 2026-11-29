`timescale 1ns/1ps
module phoenix_512bit_supertower (
    input  wire          clk, rst_n, central_in_valid,
    input  wire [3:0]    op_sel,
    input  wire [8191:0] central_hbm_in,
    output wire [2047:0] quad_core_out
);
    wire [3:0] carry_chain [0:128];
    assign carry_chain[0] = 4'b0000;

    genvar s, p, k;
    generate
        for (s = 0; s < 128; s = s + 1) begin : TIER
            wire [63:0] t_in;
            wire [15:0] t_core;
            for (p = 0; p < 16; p = p + 1) assign t_in[p*4 +: 4] = central_hbm_in[p*512 + s*4 +: 4];
            for (k = 0; k < 4; k = k + 1)  assign quad_core_out[k*512 + s*4 +: 4] = t_core[k*4 +: 4];
            phoenix_hbm_omni_4bit_slice u_slice (
                .clk(clk), .rst_n(rst_n), .central_in_valid(central_in_valid),
                .hold_en(1'b0), .bounce_trig(1'b0), .op_sel(op_sel),
                .carry_in(carry_chain[s]), .carry_out(carry_chain[s+1]),
                .central_hbm_in(t_in), .central_hbm_out(), .quad_core_out(t_core),
                .state_hold_active(), .state_bounce_active(), .valid_out(), .ring_saturated()
            );
        end
    endgenerate
endmodule

