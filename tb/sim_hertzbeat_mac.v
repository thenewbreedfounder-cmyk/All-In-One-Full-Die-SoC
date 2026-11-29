// Hertzbeat FP16 x FP16 + FP32 MAC Unit with Symmetric Pulse-Out / Bounce-Back Loop
module hertzbeat_fp16_mac_unit (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        in_valid,
    input  wire [15:0] a_fp16,
    input  wire [15:0] b_fp16,
    input  wire [31:0] c_fp32,
    output reg  [31:0] result_fp32,
    output reg         result_valid
);

    reg         pulse_active;
    reg  [31:0] bounce_acc_reg;
    wire [31:0] active_c_fp32 = (pulse_active && (c_fp32 == 32'h00000000)) ? bounce_acc_reg : c_fp32;

    wire        a_sign = a_fp16;
    wire [4:0]  a_exp  = a_fp16[14:10];
    wire [9:0]  a_frac = a_fp16[9:0];

    wire        b_sign = b_fp16;
    wire [4:0]  b_exp  = b_fp16[14:10];
    wire [9:0]  b_frac = b_fp16[9:0];

    wire [10:0] a_mant = (a_exp == 5'd0) ? {1'b0, a_frac} : {1'b1, a_frac};
    wire [10:0] b_mant = (b_exp == 5'd0) ? {1'b0, b_frac} : {1'b1, b_frac};

    wire        c_sign = active_c_fp32;
    wire [7:0]  c_exp  = active_c_fp32[30:23];
    wire [22:0] c_frac = active_c_fp32[22:0];
    wire [23:0] c_mant = (c_exp == 8'd0) ? {1'b0, c_frac} : {1'b1, c_frac};

    reg        s1_valid, s1_sign_p, s1_sign_c, s1_is_zero_p, s1_is_zero_c;
    reg [9:0]  s1_exp_p_raw;
    reg [7:0]  s1_exp_c;
    reg [21:0] s1_mant_p;
    reg [23:0] s1_mant_c;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid     <= 1'b0;
            s1_sign_p    <= 1'b0;
            s1_sign_c    <= 1'b0;
            s1_exp_p_raw <= 10'd0;
            s1_exp_c     <= 8'd0;
            s1_mant_p    <= 22'd0;
            s1_mant_c    <= 24'd0;
            s1_is_zero_p <= 1'b1;
            s1_is_zero_c <= 1'b1;
        end else begin
            s1_valid  <= in_valid;
            s1_sign_p <= a_sign ^ b_sign;
            s1_sign_c <= c_sign;
            if (a_exp == 5'd0 || b_exp == 5'd0) begin
                s1_exp_p_raw <= 10'd0;
                s1_is_zero_p <= 1'b1;
            end else begin
                s1_exp_p_raw <= {5'b0, a_exp} + {5'b0, b_exp} + 10'd97;
                s1_is_zero_p <= 1'b0;
            end
            s1_exp_c     <= c_exp;
            s1_mant_p    <= a_mant * b_mant;
            s1_mant_c    <= c_mant;
            s1_is_zero_c <= (c_exp == 8'd0 && c_frac == 23'd0);
        end
    end

    reg        s2_valid, s2_sign_p, s2_sign_c;
    reg [7:0]  s2_common_exp;
    reg [27:0] s2_aligned_p, s2_aligned_c;

    wire [23:0] s1_p_norm_mant = s1_mant_p ? {s1_mant_p[21:0], 2'b00} : {s1_mant_p[20:0], 3'b000};
    wire [7:0]  s1_p_norm_exp  = s1_mant_p ? (s1_exp_p_raw[7:0] + 8'd1) : s1_exp_p_raw[7:0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s2_valid      <= 1'b0;
            s2_sign_p     <= 1'b0;
            s2_sign_c     <= 1'b0;
            s2_common_exp <= 8'd0;
            s2_aligned_p  <= 28'd0;
            s2_aligned_c  <= 28'd0;
        end else begin
            s2_valid  <= s1_valid;
            s2_sign_p <= s1_sign_p;
            s2_sign_c <= s1_sign_c;
            if (s1_is_zero_p && s1_is_zero_c) begin
                s2_common_exp <= 8'd0;
                s2_aligned_p  <= 28'd0;
                s2_aligned_c  <= 28'd0;
            end else if (s1_is_zero_p) begin
                s2_common_exp <= s1_exp_c;
                s2_aligned_p  <= 28'd0;
                s2_aligned_c  <= {s1_mant_c, 4'b0};
            end else if (s1_is_zero_c) begin
                s2_common_exp <= s1_p_norm_exp;
                s2_aligned_p  <= {s1_p_norm_mant, 4'b0};
                s2_aligned_c  <= 28'd0;
            end else if (s1_p_norm_exp >= s1_exp_c) begin
                s2_common_exp <= s1_p_norm_exp;
                s2_aligned_p  <= {s1_p_norm_mant, 4'b0};
                if ((s1_p_norm_exp - s1_exp_c) >= 8'd28)
                    s2_aligned_c <= 28'd0;
                else
                    s2_aligned_c <= {s1_mant_c, 4'b0} >> (s1_p_norm_exp - s1_exp_c);
            end else begin
                s2_common_exp <= s1_exp_c;
                s2_aligned_c  <= {s1_mant_c, 4'b0};
                if ((s1_exp_c - s1_p_norm_exp) >= 8'd28)
                    s2_aligned_p <= 28'd0;
                else
                    s2_aligned_p <= {s1_p_norm_mant, 4'b0} >> (s1_exp_c - s1_p_norm_exp);
            end
        end
    end

    reg        s3_valid, s3_res_sign;
    reg [7:0]  s3_common_exp;
    reg [28:0] s3_sum_raw;
    reg [28:0] sum_raw_comb;
    reg        effective_sub_comb, s3_sign_next;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s3_valid      <= 1'b0;
            s3_sum_raw    <= 29'd0;
            s3_res_sign   <= 1'b0;
            s3_common_exp <= 8'd0;
        end else begin
            s3_valid      <= s2_valid;
            s3_common_exp <= s2_common_exp;
            if (s2_valid) begin
                effective_sub_comb = s2_sign_p ^ s2_sign_c;
                if (!effective_sub_comb) begin
                    sum_raw_comb = {1'b0, s2_aligned_p} + {1'b0, s2_aligned_c};
                    s3_sign_next = s2_sign_p;
                end else if (s2_aligned_p >= s2_aligned_c) begin
                    sum_raw_comb = {1'b0, s2_aligned_p} - {1'b0, s2_aligned_c};
                    s3_sign_next = s2_sign_p;
                end else begin
                    sum_raw_comb = {1'b0, s2_aligned_c} - {1'b0, s2_aligned_p};
                    s3_sign_next = s2_sign_c;
                end
                s3_sum_raw  <= sum_raw_comb;
                s3_res_sign <= s3_sign_next;
            end else begin
                s3_sum_raw  <= 29'd0;
                s3_res_sign <= 1'b0;
            end
        end
    end

    reg        s4_valid, s4_res_sign, s4_is_zero;
    reg [7:0]  s4_exp;
    reg [27:0] s4_mant;
    reg [27:0] mant_norm_comb;
    reg [7:0]  exp_norm_comb;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s4_valid    <= 1'b0;
            s4_res_sign <= 1'b0;
            s4_is_zero  <= 1'b1;
            s4_exp      <= 8'd0;
            s4_mant     <= 28'd0;
        end else begin
            s4_valid    <= s3_valid;
            s4_res_sign <= s3_res_sign;
            if (s3_valid) begin
                mant_norm_comb = s3_sum_raw[27:0];
                exp_norm_comb  = s3_common_exp;
                if (s3_sum_raw) begin
                    mant_norm_comb = s3_sum_raw[28:1];
                    exp_norm_comb  = exp_norm_comb + 8'd1;
                end else if (mant_norm_comb != 28'd0 && !mant_norm_comb) begin
                    if      (mant_norm_comb) begin mant_norm_comb = mant_norm_comb << 1; exp_norm_comb = exp_norm_comb - 8'd1; end
                    else if (mant_norm_comb) begin mant_norm_comb = mant_norm_comb << 2; exp_norm_comb = exp_norm_comb - 8'd2; end
                    else if (mant_norm_comb) begin mant_norm_comb = mant_norm_comb << 3; exp_norm_comb = exp_norm_comb - 8'd3; end
                    else if (mant_norm_comb) begin mant_norm_comb = mant_norm_comb << 4; exp_norm_comb = exp_norm_comb - 8'd4; end
                    else if (mant_norm_comb) begin mant_norm_comb = mant_norm_comb << 5; exp_norm_comb = exp_norm_comb - 8'd5; end
                    else                         begin mant_norm_comb = mant_norm_comb << 6; exp_norm_comb = exp_norm_comb - 8'd6; end
                end
                s4_mant    <= mant_norm_comb;
                s4_exp     <= exp_norm_comb;
                s4_is_zero <= (mant_norm_comb == 28'd0);
            end else begin
                s4_mant    <= 28'd0;
                s4_exp     <= 8'd0;
                s4_is_zero <= 1'b1;
            end
        end
    end

    reg [23:0] rounded_mant;
    reg [7:0]  final_exp;
    reg        guard, round_bit, sticky, round_up;
    reg [31:0] next_fp32;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_valid   <= 1'b0;
            result_fp32    <= 32'd0;
            bounce_acc_reg <= 32'd0;
            pulse_active   <= 1'b0;
        end else begin
            result_valid <= s4_valid;
            if (s4_valid) begin
                rounded_mant = s4_mant[27:4];
                final_exp    = s4_exp;
                guard        = s4_mant;
                round_bit    = s4_mant;
                sticky       = |s4_mant[1:0];
                round_up     = guard && (round_bit || sticky || rounded_mant);
                if (round_up) begin
                    rounded_mant = rounded_mant + 24'd1;
                    if (!rounded_mant)
                        final_exp = final_exp + 8'd1;
                end
                next_fp32      = s4_is_zero ? 32'd0 : {s4_res_sign, final_exp, rounded_mant[22:0]};
                result_fp32    <= next_fp32;
                bounce_acc_reg <= next_fp32;
                pulse_active   <= 1'b1;
            end
        end
    end

endmodule
