`default_nettype none

module noc_router_node #(
    parameter integer COORD_WIDTH = 4,
    parameter integer FLIT_WIDTH  = 64
)(
    input  wire                   clk,
    input  wire                   rst_n,
    input  wire [COORD_WIDTH-1:0] router_x,
    input  wire [COORD_WIDTH-1:0] router_y,
    input  wire [COORD_WIDTH-1:0] dest_x,
    input  wire [COORD_WIDTH-1:0] dest_y,
    input  wire                   flit_valid_in,
    input  wire [FLIT_WIDTH-1:0]  flit_data_in,
    output reg                    flit_valid_out,
    output reg  [2:0]             route_port_out,
    output reg  [FLIT_WIDTH-1:0]  flit_data_out,
    output reg                    coproc_local_trig
);
    reg [COORD_WIDTH-1:0] rx_r, ry_r, dx_r, dy_r;
    reg                   valid_r;
    reg [FLIT_WIDTH-1:0]  data_r;
    wire [2:0]            route_comb;

    // Guard against unknown/floating coordinates in simulation & power-up
    wire coord_known = ((^rx_r !== 1'bx) && (^ry_r !== 1'bx) && (^dx_r !== 1'bx) && (^dy_r !== 1'bx));

    noc_route_xy #(.COORD_WIDTH(COORD_WIDTH)) u_xy (
        .router_x(rx_r),
        .router_y(ry_r),
        .dest_x(dx_r),
        .dest_y(dy_r),
        .route(route_comb)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_r              <= {COORD_WIDTH{1'b0}};
            ry_r              <= {COORD_WIDTH{1'b0}};
            dx_r              <= {COORD_WIDTH{1'b0}};
            dy_r              <= {COORD_WIDTH{1'b0}};
            valid_r           <= 1'b0;
            data_r            <= {FLIT_WIDTH{1'b0}};
            flit_valid_out    <= 1'b0;
            route_port_out    <= 3'd0;
            flit_data_out     <= {FLIT_WIDTH{1'b0}};
            coproc_local_trig <= 1'b0;
        end else begin
            rx_r    <= router_x;
            ry_r    <= router_y;
            dx_r    <= dest_x;
            dy_r    <= dest_y;
            valid_r <= flit_valid_in;
            data_r  <= flit_data_in;

            flit_valid_out    <= valid_r && coord_known;
            route_port_out    <= coord_known ? route_comb : 3'd0;
            flit_data_out     <= data_r;
            coproc_local_trig <= valid_r && coord_known && (route_comb == 3'd0);
        end
    end
endmodule
`default_nettype wire
