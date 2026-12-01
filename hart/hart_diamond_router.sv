// Asynchronous 4-Port Diamond Router (Diagonal Mesh Switch)
module hart_diamond_router #(
    parameter int DATA_WIDTH = 32
) (
    input  logic                  clk_i,
    input  logic                  rst_ni,
    // 4 Diagonal Ports: [0]=NW, [1]=NE, [2]=SW, [3]=SE
    input  logic [3:0]            port_valid_i,
    output logic [3:0]            port_ready_o,
    input  logic [DATA_WIDTH-1:0] port_data_i,

    output logic [3:0]            port_valid_o,
    input  logic [3:0]            port_ready_i,
    output logic [DATA_WIDTH-1:0] port_data_o [4]
);

    logic [1:0] rr_ptr;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            rr_ptr <= 2'd0;
        end else if (|port_valid_i) begin
            rr_ptr <= rr_ptr + 2'd1;
        end
    end

    // Rudimentary wormhole/pass-through diagonal cross-routing
    always_comb begin
        port_valid_o = 4'b0000;
        port_ready_o = 4'b0000;
        for (int i = 0; i < 4; i++) begin
            port_data_o[i] = '0;
        end

        // Cross-diagonal pass-through: NW(0)<->SE(3), NE(1)<->SW(2)
        if (port_valid_i[0] && port_ready_i[3]) begin
            port_valid_o[3] = 1'b1;
            port_data_o[3]  = port_data_i[0];
            port_ready_o[0] = 1'b1;
        end
        if (port_valid_i[3] && port_ready_i[0]) begin
            port_valid_o[0] = 1'b1;
            port_data_o[0]  = port_data_i[3];
            port_ready_o[3] = 1'b1;
        end
        if (port_valid_i[1] && port_ready_i[2]) begin
            port_valid_o[2] = 1'b1;
            port_data_o[2]  = port_data_i[1];
            port_ready_o[1] = 1'b1;
        end
        if (port_valid_i[2] && port_ready_i[1]) begin
            port_valid_o[1] = 1'b1;
            port_data_o[1]  = port_data_i[2];
            port_ready_o[2] = 1'b1;
        end
    end

endmodule
