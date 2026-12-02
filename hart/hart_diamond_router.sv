// Power-Optimized Asynchronous 4-Port Diamond Router (Packed Vectors, Full 64-Bit Width)
module hart_diamond_router #(
    parameter integer DATA_WIDTH = 64
) (
    input  wire                    clk_i,
    input  wire                    rst_ni,
    // 4 Diagonal Ports: [0]=NW, [1]=NE, [2]=SW, [3]=SE
    input  wire [3:0]              port_valid_i,
    output reg  [3:0]              port_ready_o,
    input  wire [4*DATA_WIDTH-1:0] port_data_i,

    output reg  [3:0]              port_valid_o,
    input  wire [3:0]              port_ready_i,
    output reg  [4*DATA_WIDTH-1:0] port_data_o
);

    wire [DATA_WIDTH-1:0] p_in_0 = port_data_i[0*DATA_WIDTH +: DATA_WIDTH];
    wire [DATA_WIDTH-1:0] p_in_1 = port_data_i[1*DATA_WIDTH +: DATA_WIDTH];
    wire [DATA_WIDTH-1:0] p_in_2 = port_data_i[2*DATA_WIDTH +: DATA_WIDTH];
    wire [DATA_WIDTH-1:0] p_in_3 = port_data_i[3*DATA_WIDTH +: DATA_WIDTH];

    reg [DATA_WIDTH-1:0] p_out_0;
    reg [DATA_WIDTH-1:0] p_out_1;
    reg [DATA_WIDTH-1:0] p_out_2;
    reg [DATA_WIDTH-1:0] p_out_3;

    // Operand-isolated diagonal crossover: outputs only toggle when valid & ready
    always @(*) begin
        port_valid_o = 4'b0000;
        port_ready_o = 4'b0000;
        p_out_0      = {DATA_WIDTH{1'b0}};
        p_out_1      = {DATA_WIDTH{1'b0}};
        p_out_2      = {DATA_WIDTH{1'b0}};
        p_out_3      = {DATA_WIDTH{1'b0}};

        // NW(0) <-> SE(3)
        if (port_valid_i[0] && port_ready_i[3]) begin
            port_valid_o[3] = 1'b1;
            p_out_3         = p_in_0;
            port_ready_o[0] = 1'b1;
        end
        if (port_valid_i[3] && port_ready_i[0]) begin
            port_valid_o[0] = 1'b1;
            p_out_0         = p_in_3;
            port_ready_o[3] = 1'b1;
        end

        // NE(1) <-> SW(2)
        if (port_valid_i[1] && port_ready_i[2]) begin
            port_valid_o[2] = 1'b1;
            p_out_2         = p_in_1;
            port_ready_o[1] = 1'b1;
        end
        if (port_valid_i[2] && port_ready_i[1]) begin
            port_valid_o[1] = 1'b1;
            p_out_1         = p_in_2;
            port_ready_o[2] = 1'b1;
        end

        port_data_o = {p_out_3, p_out_2, p_out_1, p_out_0};
    end

    // Keep clk_i/rst_ni cleanly referenced for CDC lint parity
    wire _unused_router = &{1'b0, clk_i, rst_ni};

endmodule
