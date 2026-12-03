`default_nettype none

module phoenix_hbm_omni_4bit #(
    parameter integer SLICE_BITS = 4,
    parameter integer NUM_CORES  = 4,
    parameter integer NUM_CACHES = 4,
    parameter integer NUM_RAMS   = 8,
    parameter integer HBM_PORTS  = 16
)(
    input  wire                                clk,
    input  wire                                rst_n,
    input  wire                                central_in_valid,
    input  wire                                hold_en,
    input  wire                                bounce_trig,
    input  wire [3:0]                          op_sel,
    input  wire [(HBM_PORTS*SLICE_BITS)-1:0]   central_hbm_in,
    output reg  [(HBM_PORTS*SLICE_BITS)-1:0]   central_hbm_out,
    output reg  [(NUM_CORES*SLICE_BITS)-1:0]   quad_core_out,
    output reg                                 state_hold_active,
    output reg                                 state_bounce_active,
    output reg                                 valid_out,
    output reg                                 ring_saturated
);

    localparam integer TOTAL_HBM_BITS  = HBM_PORTS * SLICE_BITS;
    localparam integer TOTAL_CORE_BITS = NUM_CORES * SLICE_BITS;

    localparam [1:0] ST_EXEC   = 2'b00;
    localparam [1:0] ST_HOLD   = 2'b01;
    localparam [1:0] ST_BOUNCE = 2'b10;

    reg [1:0]                        exec_state;
    reg [3:0]                        bounce_cnt;
    reg [3:0]                        op_sel_r;
    reg                              hold_en_r;
    reg                              bounce_trig_r;
    reg                              central_in_valid_r;
    reg [(HBM_PORTS*SLICE_BITS)-1:0] central_hbm_in_r;

    reg [SLICE_BITS-1:0] hbm_pool    [0:HBM_PORTS-1];
    reg [SLICE_BITS-1:0] cache_node  [0:NUM_CACHES-1];
    reg [SLICE_BITS-1:0] ram_bank    [0:NUM_RAMS-1];
    reg [SLICE_BITS-1:0] core_acc    [0:NUM_CORES-1];
    reg [SLICE_BITS-1:0] core_shadow [0:NUM_CORES-1];
    reg [SLICE_BITS-1:0] alu_comb    [0:NUM_CORES-1];
    reg [SLICE_BITS-1:0] alu_pipe    [0:NUM_CORES-1];

    wire [SLICE_BITS-1:0] core_op_a [0:NUM_CORES-1];
    wire [SLICE_BITS-1:0] core_op_b [0:NUM_CORES-1];

    assign core_op_a[0] = cache_node[0];
    assign core_op_b[0] = ram_bank[0];
    assign core_op_a[1] = cache_node[1];
    assign core_op_b[1] = ram_bank[2];
    assign core_op_a[2] = cache_node[2];
    assign core_op_b[2] = ram_bank[4];
    assign core_op_a[3] = cache_node[3];
    assign core_op_b[3] = ram_bank[6];

    integer c;
    always @(*) begin
        for (c = 0; c < NUM_CORES; c = c + 1) begin
            case (op_sel_r)
                4'b0000: alu_comb[c] = core_op_a[c] + core_op_b[c];
                4'b0001: alu_comb[c] = core_op_a[c] - core_op_b[c];
                4'b0010: alu_comb[c] = core_op_a[c] ^ core_op_b[c];
                4'b0011: alu_comb[c] = core_op_a[c] & core_op_b[c];
                4'b0100: alu_comb[c] = core_op_a[c] | core_op_b[c];
                4'b0101: alu_comb[c] = {core_op_a[c][SLICE_BITS-2:0], core_op_a[c][SLICE_BITS-1]};
                4'b0110: alu_comb[c] = {core_op_a[c][0], core_op_a[c][SLICE_BITS-1:1]};
                4'b0111: alu_comb[c] = ~core_op_a[c];
                default: alu_comb[c] = core_op_a[c] ^ core_shadow[c];
            endcase
        end
    end

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exec_state          <= ST_EXEC;
            central_hbm_out     <= {TOTAL_HBM_BITS{1'b0}};
            quad_core_out       <= {TOTAL_CORE_BITS{1'b0}};
            state_hold_active   <= 1'b0;
            state_bounce_active <= 1'b0;
            ring_saturated      <= 1'b0;
            bounce_cnt          <= 4'd0;
            op_sel_r            <= 4'd0;
            hold_en_r           <= 1'b0;
            bounce_trig_r       <= 1'b0;
            central_in_valid_r  <= 1'b0;
            central_hbm_in_r    <= {(HBM_PORTS*SLICE_BITS){1'b0}};
            valid_out           <= 1'b0;

            for (i = 0; i < HBM_PORTS; i = i + 1)  hbm_pool[i]    <= {SLICE_BITS{1'b0}};
            for (i = 0; i < NUM_CACHES; i = i + 1) cache_node[i]  <= {SLICE_BITS{1'b0}};
            for (i = 0; i < NUM_RAMS; i = i + 1)   ram_bank[i]    <= {SLICE_BITS{1'b0}};
            for (i = 0; i < NUM_CORES; i = i + 1) begin
                core_acc[i]    <= {SLICE_BITS{1'b0}};
                alu_pipe[i]    <= {SLICE_BITS{1'b0}};
                core_shadow[i] <= {SLICE_BITS{1'b0}};
            end
        end else begin
            op_sel_r           <= op_sel;
            hold_en_r          <= hold_en;
            bounce_trig_r      <= bounce_trig;
            central_in_valid_r <= central_in_valid;
            central_hbm_in_r   <= central_hbm_in;

            for (i = 0; i < NUM_CORES; i = i + 1) alu_pipe[i] <= alu_comb[i];

            if (central_in_valid_r) begin
                for (i = 0; i < HBM_PORTS; i = i + 1) begin
                    hbm_pool[i] <= central_hbm_in_r[i*SLICE_BITS +: SLICE_BITS];
                end
                cache_node[0] <= central_hbm_in_r[0*SLICE_BITS  +: SLICE_BITS];
                cache_node[1] <= central_hbm_in_r[4*SLICE_BITS  +: SLICE_BITS];
                cache_node[2] <= central_hbm_in_r[8*SLICE_BITS  +: SLICE_BITS];
                cache_node[3] <= central_hbm_in_r[12*SLICE_BITS +: SLICE_BITS];

                core_shadow[0] <= central_hbm_in_r[1*SLICE_BITS  +: SLICE_BITS];
                core_shadow[1] <= central_hbm_in_r[5*SLICE_BITS  +: SLICE_BITS];
                core_shadow[2] <= central_hbm_in_r[9*SLICE_BITS  +: SLICE_BITS];
                core_shadow[3] <= central_hbm_in_r[13*SLICE_BITS +: SLICE_BITS];

                ram_bank[0] <= central_hbm_in_r[15*SLICE_BITS +: SLICE_BITS];
                ram_bank[1] <= central_hbm_in_r[2*SLICE_BITS  +: SLICE_BITS];
                ram_bank[2] <= central_hbm_in_r[3*SLICE_BITS  +: SLICE_BITS];
                ram_bank[3] <= central_hbm_in_r[6*SLICE_BITS  +: SLICE_BITS];
                ram_bank[4] <= central_hbm_in_r[7*SLICE_BITS  +: SLICE_BITS];
                ram_bank[5] <= central_hbm_in_r[10*SLICE_BITS +: SLICE_BITS];
                ram_bank[6] <= central_hbm_in_r[11*SLICE_BITS +: SLICE_BITS];
                ram_bank[7] <= central_hbm_in_r[14*SLICE_BITS +: SLICE_BITS];
            end

            case (exec_state)
                ST_EXEC: begin
                    if (hold_en_r) begin
                        exec_state          <= ST_HOLD;
                        state_hold_active   <= 1'b1;
                        state_bounce_active <= 1'b0;
                        valid_out           <= 1'b0;
                        for (i = 0; i < NUM_CORES; i = i + 1) core_shadow[i] <= alu_pipe[i];
                    end else if (bounce_trig_r) begin
                        exec_state          <= ST_BOUNCE;
                        state_hold_active   <= 1'b0;
                        state_bounce_active <= 1'b1;
                        valid_out           <= 1'b1;
                        for (i = 0; i < NUM_CORES; i = i + 1) core_acc[i] <= {alu_pipe[i][1:0], alu_pipe[i][3:2]};
                    end else begin
                        state_hold_active   <= 1'b0;
                        state_bounce_active <= 1'b0;
                        valid_out           <= 1'b1;
                        for (i = 0; i < NUM_CORES; i = i + 1) begin
                            core_acc[i]    <= alu_pipe[i];
                            core_shadow[i] <= alu_pipe[i];
                        end

                        if (!central_in_valid_r) begin
                            cache_node[0] <= alu_pipe[3];
                            cache_node[1] <= alu_pipe[0];
                            cache_node[2] <= alu_pipe[1];
                            cache_node[3] <= alu_pipe[2];

                            ram_bank[0] <= alu_pipe[3];
                            ram_bank[1] <= ram_bank[0];
                            ram_bank[2] <= alu_pipe[0];
                            ram_bank[3] <= ram_bank[2];
                            ram_bank[4] <= alu_pipe[1];
                            ram_bank[5] <= ram_bank[4];
                            ram_bank[6] <= alu_pipe[2];
                            ram_bank[7] <= ram_bank[6];

                            hbm_pool[0]  <= alu_pipe[0];
                            hbm_pool[4]  <= alu_pipe[1];
                            hbm_pool[8]  <= alu_pipe[2];
                            hbm_pool[12] <= alu_pipe[3];
                        end
                    end
                end

                ST_HOLD: begin
                    if (!hold_en_r) begin
                        exec_state        <= ST_EXEC;
                        state_hold_active <= 1'b0;
                        valid_out         <= 1'b1;
                    end else begin
                        state_hold_active <= 1'b1;
                        valid_out         <= 1'b0;
                    end
                    for (i = 0; i < NUM_CORES; i = i + 1) core_acc[i] <= core_shadow[i];
                end

                ST_BOUNCE: begin
                    state_hold_active <= 1'b0;
                    valid_out         <= 1'b1;
                    if (!bounce_trig_r) begin
                        exec_state          <= ST_EXEC;
                        state_bounce_active <= 1'b0;
                        ring_saturated      <= 1'b0;
                        bounce_cnt          <= 4'd0;
                    end else begin
                        state_bounce_active <= 1'b1;
                        if (bounce_cnt < 4'd15) bounce_cnt <= bounce_cnt + 4'd1;
                        ring_saturated <= (bounce_cnt >= 4'd7);
                    end
                    for (i = 0; i < NUM_CORES; i = i + 1) core_acc[i] <= core_shadow[i] ^ alu_pipe[i];
                end

                default: exec_state <= ST_EXEC;
            endcase

            quad_core_out <= {core_acc[3], core_acc[2], core_acc[1], core_acc[0]};
            for (i = 0; i < HBM_PORTS; i = i + 1) begin
                central_hbm_out[i*SLICE_BITS +: SLICE_BITS] <= hbm_pool[i];
            end
        end
    end

endmodule
`default_nettype wire
