`timescale 1ns / 1ps

module fp_div (
    input clk, reset, start,
    output reg busy, done,
    input [31:0] a, b,
    output reg [31:0] out
);
    localparam IDLE = 2'd0,S0 = 2'd1, S1 = 2'd2, S2 = 2'd3;//存数据，初始化，启动，打包
    reg [1:0] state;
    reg [4:0] cycle_count; // 用于跟踪除法的周期数
    
    reg[31:0] a_r, b_r; // 打一拍存储输入数据

    wire sign = a_r[31] ^ b_r[31];
    wire [7:0] exp_a = a_r[30:23], exp_b = b_r[30:23];
    wire [23:0] mant_a = {1'b1, a_r[22:0]}, mant_b = {1'b1, b_r[22:0]};

    wire signed [9:0] exp_sub = $signed({2'b0, exp_a}) - $signed({2'b0, exp_b}) + 10'sd127;
    
    reg  signed [9:0] exp_base;
    reg sign_r;
    reg [24:0] q; // 商
    reg [23:0] rem;// 余数
    reg [23:0] mb_reg;// 保存除数的尾数
    // 迭代
    wire [24:0] trial = {rem, 1'b0};
    wire q_bit = (trial >= {1'b0, mb_reg});
    wire [23:0] rem_next = q_bit ? (trial - {1'b0, mb_reg}) : trial[23:0];
    // 舍入
    wire [31:0] rounded;
    fp_round_pack u_round(sign_r, exp_base, q[24:1], q[0], (rem != 24'd0), rounded);

    //判断0
    wire a_zero = (exp_a == 8'd0); // 本方案把次正规数也视作 0
    wire b_zero = (exp_b == 8'd0);
    wire a_inf  = (exp_a == 8'hFF) && (a_r[22:0] == 23'd0);
    wire b_inf  = (exp_b == 8'hFF) && (b_r[22:0] == 23'd0);
    wire a_nan  = (exp_a == 8'hFF) && (a_r[22:0] != 23'd0);
    wire b_nan  = (exp_b == 8'hFF) && (b_r[22:0] != 23'd0);

    reg special,special_r;
    reg [31:0] special_val, special_val_r;
    always @(*) begin
        special = 1'b1;
        if (a_nan || b_nan)                               special_val = 32'h7fc0_0000;        // 1. 含 NaN -> qNaN
        else if ((a_zero && b_zero) || (a_inf && b_inf))  special_val = 32'h7fc0_0000;        // 2. 0/0 或 ∞/∞ -> qNaN
        else if (a_inf || b_zero)                         special_val = {sign, 8'hFF, 23'd0}; // 3. 除0或∞/有限 -> ±Inf
        else if (a_zero || b_inf)                         special_val = {sign, 31'd0};        // 4. 0/有限或有限/∞ -> ±0
        else begin
            special     = 1'b0;
            special_val = 32'd0;
        end
    end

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
                    sign_r <= sign;
                    cycle_count <= 5'd0; // 重置周期计数器
                    mb_reg <= mant_b; // 保存除数的尾数
                    q <= 25'd1; // 初始化商

                    if(mant_a >= mant_b) begin
                        rem <= mant_a - mant_b;
                        exp_base <= exp_sub;
                    end else begin
                        rem <= {mant_a, 1'b0} - {1'b0, mant_b};
                        exp_base <= exp_sub - 10'sd1;
                    end

                    special_r     <= special;
                    special_val_r <= special_val;
                    state         <= special ? S2 : S1; // 特殊值直接跳 S2，不用白等 24 拍！
                end
                S1: begin
                    rem <= rem_next;
                    q <= {q[23:0], q_bit};
                    cycle_count <= cycle_count + 5'd1; // 增加周期计数器
                    if(cycle_count == 5'd23) begin
                        state <= S2;
                    end else begin
                        state <= S1;
                    end
                end
                S2: begin
                    out <= special_r ? special_val_r : rounded; 
                    busy <= 1'b0;
                    done <= 1'b1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule