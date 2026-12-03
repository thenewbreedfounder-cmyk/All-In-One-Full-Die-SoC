`timescale 1ns / 1ps
module hertzbeat_core (
input wire clk,input wire rst_n,output reg [63:0] addr_out,output reg [511:0] wdata_out,output reg we_out
);
reg [31:0] pc;
always @(posedge clk or negedge rst_n) begin
 if(!rst_n) begin pc<=32'h0;addr_out<=64'h0;wdata_out<=512'h0;we_out<=1'b0; end
 else begin pc<=pc+4;addr_out<={32'h00001000,pc};wdata_out<={16{pc}};we_out<=(pc[4]==1'b1); end
end
endmodule
