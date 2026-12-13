`timescale 1ns / 1ps

module fp_addsub (
    input clk, reset, start,
    output reg busy, done,
    input [31:0] a, b,
    input is_sub, // 指示是否为减法操作
    output reg [31:0] out
);
    localparam IDLE = 2'd0,S0 = 2'd1, S1 = 2'd2, S2 = 2'd3;//第一拍存数据，第二拍取符号位、指数、尾数，预处理大数小数，第三拍移位加法，第四拍选择+舍入

    //第1拍
    reg [1:0] state;
    reg [31:0] a_r, b_r;
    reg is_sub_r;
    // 取符号位、指数、尾数
    wire sa = a_r[31];
    wire sb = b_r[31] ^ is_sub_r; // 减法->翻转b的符号位，后面全部加法
    wire [7:0] exp_a = a_r[30:23], exp_b = b_r[30:23];
    wire [23:0] mant_a = {1'b1, a_r[22:0]}, mant_b = {1'b1, b_r[22:0]};

    // 特殊值判断
    wire a_zero = (exp_a == 8'd0); // 本方案把次正规数也视作 0
    wire b_zero = (exp_b == 8'd0);
    wire a_inf  = (exp_a == 8'hFF) && (a_r[22:0] == 23'd0);
    wire b_inf  = (exp_b == 8'hFF) && (b_r[22:0] == 23'd0);
    wire a_nan  = (exp_a == 8'hFF) && (a_r[22:0] != 23'd0);
    wire b_nan  = (exp_b == 8'hFF) && (b_r[22:0] != 23'd0);

    reg special;
    reg [31:0] special_val;
    always @(*) begin
        special = 1'b1;
        if (a_nan || b_nan)                    special_val = 32'h7fc0_0000;
        else if (a_inf && b_inf && (sa != sb)) special_val = 32'h7fc0_0000;
        else if (a_inf)                        special_val = {sa, 8'hFF, 23'd0}; 
        else if (b_inf)                        special_val = {sb, 8'hFF, 23'd0};   
        else if (a_zero && b_zero)             special_val = {(sa & sb), 31'd0};   
        else if (a_zero)                       special_val = {sb, b_r[30:0]};       
        else if (b_zero)                       special_val = {sa, a_r[30:0]};       
        else begin
            special     = 1'b0;
            special_val = 32'd0;
        end
    end
    //第2拍
    //保证前一个数大于后一个数
    wire        a_ge_b = ({exp_a, mant_a} >= {exp_b, mant_b});
    wire        s_big  = a_ge_b ? sa : sb;
    wire        s_sml  = a_ge_b ? sb : sa;
    wire [7:0]  e_big  = a_ge_b ? exp_a : exp_b;
    //wire [7:0]  e_sml  = a_ge_b ? exp_b : exp_a;
    wire [23:0] m_big  = a_ge_b ? mant_a : mant_b;
    wire [23:0] m_sml  = a_ge_b ? mant_b : mant_a;
    wire        eff_sub = s_big ^ s_sml; // 1=异号做减法，0=同号做加法
    //移位
    //wire [7:0]  exp_diff  = e_big - e_sml;
        // 直接用 8 位阶码并行算绝对差，不再串行等待 31 位 a_ge_b（数学上 100% 等价）
    wire [7:0]  diff_ab   = exp_a - exp_b;
    wire [7:0]  diff_ba   = exp_b - exp_a;
    wire [7:0]  exp_diff  = (exp_a >= exp_b) ? diff_ab : diff_ba;


    wire [4:0]  shift_amt = (exp_diff > 8'd26) ? 5'd26 : exp_diff[4:0];
    wire [49:0] shifted   = {m_sml, 26'd0} >> shift_amt;

    wire [26:0] m_big_ext = {m_big, 3'b000};
    wire [26:0] m_sml_ext = {shifted[49:24], |shifted[23:0]}; // {M[23:0], G, R, S}

    // 第3拍
    reg s_big_r;
    reg [7:0] e_big_r;
    reg eff_sub_r;
    reg [26:0] m_big_r, m_sml_r;
    reg special_r;
    reg [31:0] special_val_r;

    wire [27:0] sum = eff_sub_r ? ({1'b0, m_big_r} - {1'b0, m_sml_r})
                            : ({1'b0, m_big_r} + {1'b0, m_sml_r});
    reg [27:0] sum_r;

    integer i;
    reg [4:0] lz;
    reg [4:0] lz_r;
    always @(*) begin
        lz = 5'd27; // 全 0 时默认 27
        for (i = 0; i <= 26; i = i + 1) begin
            if (sum[i]) lz = 5'd26 - i;
        end
    end
    // 第4拍 舍入
    
    wire [26:0] norm_left = {sum_r[26:1], 1'b0} << lz_r; //

    reg res_zero;
    reg [23:0] mant_n;
    reg g_n, s_n;
    reg signed [9:0] exp_n;

    always @(*) begin
        res_zero = 1'b0;
        mant_n   = 24'd0;
        g_n      = 1'b0;
        s_n      = 1'b0;
        exp_n    = $signed({2'b0, e_big_r});

        if (sum_r == 28'd0) begin// 1. 相加结果为 0
            res_zero = 1'b1;
        end else if (sum_r[27]) begin// 2. 结果溢出，右移 1 位，阶码 + 1
            mant_n = sum_r[27:4];
            g_n    = sum_r[3];
            s_n    = |sum_r[2:0];
            exp_n  = $signed({2'b0, e_big_r}) + 10'sd1;
        end else if (sum_r[26]) begin
        // 3. 已经规格化，不移位
            mant_n = sum_r[26:3];
            g_n    = sum_r[2];
            s_n    = sum_r[1] | sum_r[0];
            exp_n  = $signed({2'b0, e_big_r});
        end else begin
        // 4. 异号相减借位/抵消，左移 lz_r 位，阶码 - lz_r
            mant_n = norm_left[26:3];
            g_n    = norm_left[2];
            s_n    = sum_r[0];
            exp_n  = $signed({2'b0, e_big_r}) - $signed({5'b0, lz_r});
        end
    end
    wire [31:0] rounded;fp_round_pack u_round(s_big_r, exp_n, mant_n, g_n, s_n, rounded);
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
                    is_sub_r <= is_sub;
                    busy <= 1'b1;
                    state <= S0;
                end
                S0: begin
                    s_big_r <= s_big;
                    e_big_r <= e_big;
                    eff_sub_r <= eff_sub;
                    m_big_r <= m_big_ext;
                    m_sml_r <= m_sml_ext;

                    special_r <= special;
                    special_val_r <= special_val;
                    state <= special ? S2 : S1;
                end
                S1: begin
                    sum_r <= sum;
                    lz_r <= lz;
                    state      <= S2;
                end
                S2: begin
                    out   <= special_r ? special_val_r : (res_zero ? 32'd0 : rounded);
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule