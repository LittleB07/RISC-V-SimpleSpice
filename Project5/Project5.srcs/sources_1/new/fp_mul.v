`timescale 1ns / 1ps

module fp_mul (
    input clk, reset, start,
    output reg busy, done,
    input [31:0] a, b,
    output reg [31:0] out
);
    localparam IDLE = 2'd0,S0 = 2'd1, S1 = 2'd2, S2 = 2'd3; // 第一拍存数据，第二拍拆位乘法，第三拍合并乘积，第四拍舍入打包
    reg [1:0] state;

    reg[31:0] a_r, b_r;

    // 拆位乘法
    wire sign = a_r[31] ^ b_r[31];
    wire [7:0] exp_a = a_r[30:23], exp_b = b_r[30:23];
    wire [23:0] mant_a = {1'b1, a_r[22:0]}, mant_b = {1'b1, b_r[22:0]};
    wire [40:0] p_lo = mant_a * mant_b[16:0];
    wire [30:0] p_hi = mant_a * mant_b[23:17];
    wire signed [9:0] exp_sum = $signed({2'b0, exp_a}) + $signed({2'b0, exp_b}) - 10'sd127;

    // 特殊值判断
    wire a_zero = (exp_a == 8'd0); // 次正规数按 0 处理
    wire b_zero = (exp_b == 8'd0);
    wire a_inf  = (exp_a == 8'hFF) && (a_r[22:0] == 23'd0);
    wire b_inf  = (exp_b == 8'hFF) && (b_r[22:0] == 23'd0);
    wire a_nan  = (exp_a == 8'hFF) && (a_r[22:0] != 23'd0);
    wire b_nan  = (exp_b == 8'hFF) && (b_r[22:0] != 23'd0);

    reg special, special_r;
    reg [31:0] special_val, special_val_r;
    always @(*) begin
        special = 1'b1;
        if (a_nan || b_nan)                              special_val = 32'h7fc0_0000;        // 1. 含 NaN -> qNaN
        else if ((a_zero && b_inf) || (a_inf && b_zero)) special_val = 32'h7fc0_0000;        // 2. 0 * ∞ -> qNaN
        else if (a_inf || b_inf)                         special_val = {sign, 8'hFF, 23'd0}; // 3. 含 ∞ -> ±Inf
        else if (a_zero || b_zero)                       special_val = {sign, 31'd0};        // 4. 含 0 -> ±0
        else begin
            special     = 1'b0;
            special_val = 32'd0;
        end
    end

    reg sign_r;
    reg [40:0] p_lo_r;
    reg [30:0] p_hi_r;
    reg signed [9:0] exp_sum_r;

    // 合并乘积
    wire [47:0] p = {7'd0, p_lo_r} + {p_hi_r, 17'd0};
    wire [23:0] mant = p[47] ? p[47:24] : p[46:23];
    wire g = p[47] ? p[23] : p[22];
    wire s = p[47] ? (|p[22:0]) : (|p[21:0]);
    wire signed [9:0] exp_norm = p[47] ? (exp_sum_r + 10'sd1) : exp_sum_r;

    reg [23:0] mant_r;
    reg g_r, s_r;
    reg signed [9:0] exp_norm_r;

    // 舍入
    wire [31:0] rounded;
    fp_round_pack u_round(sign_r, exp_norm_r, mant_r, g_r, s_r, rounded);
    //4拍状态机
    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            busy  <= 1'b0;
            done  <= 1'b0;
            out   <= 32'd0;
        end else begin
            done <= 1'b0;
            case (state)
                IDLE: if (start && !done) begin
                    a_r <= a;
                    b_r <= b;
                    busy <= 1'b1;
                    state <= S0;
                end
                S0: begin
                    sign_r        <= sign;
                    p_lo_r        <= p_lo;
                    p_hi_r        <= p_hi;
                    exp_sum_r     <= exp_sum;
                    special_r     <= special;
                    special_val_r <= special_val;
                    state         <= special ? S2 : S1;
                end
                S1: begin
                    mant_r     <= mant;
                    g_r        <= g;
                    s_r        <= s;
                    exp_norm_r <= exp_norm;
                    state      <= S2;
                end
                S2: begin
                    out   <= special_r ? special_val_r : rounded;
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule