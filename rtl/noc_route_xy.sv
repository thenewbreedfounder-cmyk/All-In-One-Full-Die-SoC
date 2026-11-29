// New Breed Network-on-Chip: deterministic XY routing primitive.
// This is the routing layer of the unified embodiment stack; it is not a standalone chip.
module noc_route_xy #(
    parameter integer COORD_WIDTH = 4
) (
    input  wire [COORD_WIDTH-1:0] router_x,
    input  wire [COORD_WIDTH-1:0] router_y,
    input  wire [COORD_WIDTH-1:0] dest_x,
    input  wire [COORD_WIDTH-1:0] dest_y,
    output reg  [2:0] route
);
    localparam [2:0] PORT_LOCAL = 3'd0;
    localparam [2:0] PORT_NORTH = 3'd1;
    localparam [2:0] PORT_SOUTH = 3'd2;
    localparam [2:0] PORT_EAST  = 3'd3;
    localparam [2:0] PORT_WEST  = 3'd4;
    // Dimension order is X first, then Y. LOCAL is selected only at destination.
    always @* begin
        if (dest_x > router_x)
            route = PORT_EAST;
        else if (dest_x < router_x)
            route = PORT_WEST;
        else if (dest_y > router_y)
            route = PORT_NORTH;
        else if (dest_y < router_y)
            route = PORT_SOUTH;
        else
            route = PORT_LOCAL;
    end
endmodule
