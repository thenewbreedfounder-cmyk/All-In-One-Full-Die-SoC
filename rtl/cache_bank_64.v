module cache_bank_64 #(parameter ID = 0, DEPTH = 64, WIDTH = 64) (
  input  wire              clk,
  input  wire              rst_n,
  input  wire              we,
  input  wire              re,
  input  wire [63:0]       addr,
  input  wire [WIDTH-1:0]  wdata,
  output reg  [WIDTH-1:0]  rdata,
  output reg               ready
);
  reg [WIDTH-1:0] mem [0:255];
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ready <= 1'b0;
      rdata <= {WIDTH{1'b0}};
    end else begin
      ready <= 1'b1;
      if (we) mem[addr[7:0]] <= wdata;
      if (re) rdata <= mem[addr[7:0]];
    end
  end
endmodule
