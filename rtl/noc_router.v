`timescale 1ns / 1ps
module noc_router (
input wire clk,input wire rst_n,
input wire [63:0] c0_addr,input wire [511:0] c0_wdata,input wire c0_we,
input wire [63:0] c1_addr,input wire [511:0] c1_wdata,input wire c1_we,
output reg [63:0] routed_addr,output reg [511:0] routed_data,output reg routed_we
);
reg toggle;
always @(posedge clk or negedge rst_n) begin
 if(!rst_n) begin toggle<=1'b0;routed_addr<=64'h0;routed_data<=512'h0;routed_we<=1'b0; end
 else begin
  toggle<=~toggle;
  if(toggle) begin routed_addr<=c0_addr;routed_data<=c0_wdata;routed_we<=c0_we; end
  else begin routed_addr<=c1_addr;routed_data<=c1_wdata;routed_we<=c1_we; end
 end
end
endmodule
