module phoenix_fifo #(
    parameter WIDTH = 35,
    parameter DEPTH = 4
)(
    input wire clk,
    input wire rst,

    input wire push,
    input wire [WIDTH-1:0] din,
    output wire full,

    input wire pop,
    output wire [WIDTH-1:0] dout,
    output wire empty
);

    localparam PTR_WIDTH = (DEPTH <= 1) ? 1 : $clog2(DEPTH);
    localparam COUNT_WIDTH = $clog2(DEPTH + 1);

    reg [WIDTH-1:0] mem [0:DEPTH-1];

    reg [PTR_WIDTH-1:0] wr_ptr;
    reg [PTR_WIDTH-1:0] rd_ptr;

    reg [COUNT_WIDTH-1:0] count;

    assign full  = (count == DEPTH);
    assign empty = (count == 0);

    assign dout = mem[rd_ptr];

    wire do_push = push && !full;
    wire do_pop  = pop && !empty;

    always @(posedge clk or posedge rst) begin

        if (rst) begin

            wr_ptr <= 0;
            rd_ptr <= 0;
            count  <= 0;

        end else begin

            if (do_push) begin

                mem[wr_ptr] <= din;

                if (wr_ptr == DEPTH-1)
                    wr_ptr <= 0;
                else
                    wr_ptr <= wr_ptr + 1'b1;

            end

            if (do_pop) begin

                if (rd_ptr == DEPTH-1)
                    rd_ptr <= 0;
                else
                    rd_ptr <= rd_ptr + 1'b1;

            end

            case ({do_push, do_pop})

                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: count <= count;

            endcase

        end

    end

endmodule
