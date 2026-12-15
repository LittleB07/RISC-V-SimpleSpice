`timescale 1ns / 1ps
// Basys3 四位七段数码管显示模块，小数点 dp 接 V7 引脚，低电平点亮。
// 拨码开关 SW[1:0] 选择显示内容
//   00  显示 CPU 执行周期数，范围为 0000 到 9999，不显示小数点。
//   01  显示电压增益 Av，自动选择小数点位置，负增益占用最左一位显示负号。
//       例如共集显示 0.985，共射显示 -1.85 或 -81.4，共基显示 81.45。
//   10  显示输入电阻 Ri，单位为千欧，自动选择小数点位置。
//   11  显示输出电阻 Ro，单位为千欧，自动选择小数点位置。
// 在增益和电阻模式下，截止区显示 1---，饱和区显示 2---。
module spice_display(
    input         clk,
    input         done,
    input  [1:0]  sw,
    input  [1:0]  status,
    input  [31:0] cycles,
    input  [31:0] av,
    input  [31:0] ri,
    input  [31:0] ro,
    output reg [6:0] seg,
    output        dp,
    output [3:0]  an
);
    (* ASYNC_REG="TRUE" *) reg [1:0] sw_meta=0, mode=0;
    always @(posedge clk) begin sw_meta<=sw; mode<=sw_meta; end

    // 第一级选择待显示的数据。增益的尾数乘以 1000 后寄存，缩短组合逻辑路径。
    reg [31:0] s1_raw=0;
    reg [1:0]  s1_mode=0;
    reg [33:0] s1_prod=0;
    reg [23:0] s1_mant=0;
    reg [7:0]  s1_exp=0;
    reg        s1_sign=0;

    // 第二级保留一位舍入判断位。增益取 2000 倍绝对值后向下取整。
    // 电阻输入单位为欧姆，显示单位为千欧，因此只需将输入电阻乘以 2 后向下取整。
    reg [24:0] s2_twice=0;
    reg [1:0] s2_mode=0;
    reg s2_sign=0;

    wire [23:0] whole = s2_twice[24:1];
    // whole 的单位是显示值的千分之一。保留整数、一位或两位小数时，分别加 500、50 或 5。
    // 保留三位小数时，最低位为 1 表示余量至少为 0.0005，此时加 1。周期数无需舍入。
    // 先对绝对值加偏移量，再转成 BCD 码并选取显示位。例如 99.998 进位后显示 100.0。
    wire [23:0] bias =
        (s2_mode == 2'd0) ? 24'd0 :
        (whole >= (s2_sign ? 24'd100000 : 24'd1000000)) ? 24'd500 :
        (whole >= (s2_sign ? 24'd10000  : 24'd100000))  ? 24'd50 :
        (s2_sign || whole >= 24'd10000) ? 24'd5 :
        {23'd0, s2_twice[0]};
    wire [23:0] biased = whole + bias;

    // 第三级用 24 个时钟周期完成二进制转 BCD。每次移位前，各位中大于等于 5 的数字先加 3。
    reg [1:0]  conv_mode=0;
    reg        conv_sign=0;
    reg [23:0] binary=0;
    reg [27:0] bcd=0;
    reg [27:0] adjusted;
    reg [4:0]  remaining=0;

    reg [15:0] digits=16'hffff;
    reg [3:0]  dp_mask=4'b0000; // 掩码位为 1 时点亮对应小数点，位 3 在最左侧，位 0 在最右侧。
    reg [16:0] scan=0;

    wire [31:0] mux_raw = (mode == 2'd1) ? av :
                          (mode == 2'd2) ? ri :
                          (mode == 2'd3) ? ro : cycles;
    wire [23:0] mux_mant = {1'b1, mux_raw[22:0]};

    integer i;
    always @* begin
        adjusted = bcd;
        for (i=0; i<7; i=i+1)
            if (bcd[4*i +: 4] >= 4'd5)
                adjusted[4*i +: 4] = bcd[4*i +: 4] + 4'd3;
    end

    // 规格化浮点数的绝对值等于 24 位尾数整数乘以 2 的 (指数域 - 150) 次方。
    // 少右移一位以保留舍入判断位。电阻指数域为 150 时改为左移一位。
    wire [5:0] shift_amt = 8'd149 - s1_exp;
    wire [33:0] av_twice = s1_prod >> shift_amt;
    wire [24:0] r_twice = (s1_exp == 8'd150) ?
                          {s1_mant, 1'b0} : ({1'b0, s1_mant} >> shift_amt);

    wire [3:0] d6 = bcd[27:24];
    wire [3:0] d5 = bcd[23:20];
    wire [3:0] d4 = bcd[19:16];
    wire [3:0] d3 = bcd[15:12];
    wire [3:0] d2 = bcd[11:8];
    wire [3:0] d1 = bcd[7:4];
    wire [3:0] d0 = bcd[3:0];

    always @(posedge clk) begin
        scan <= scan + 1'b1;

        // 第一级锁存显示模式、原始数据、符号、指数和尾数乘积。
        s1_mode <= mode;
        s1_raw  <= mux_raw;
        s1_mant <= mux_mant;
        s1_exp  <= mux_raw[30:23];
        s1_sign <= (mode == 2'd1) ? mux_raw[31] : 1'b0;
        s1_prod <= mux_mant * 10'd1000;

        // 第二级先判断是否超出显示范围，再截取所需位宽，避免大数截断后变成小数。
        s2_mode <= s1_mode;
        s2_sign <= s1_sign;
        if (s1_mode == 2'd0) begin
            s2_twice <= (s1_raw > 32'd9999) ? 25'd19998 : {s1_raw[23:0], 1'b0};
        end else if (s1_mode == 2'd1) begin
            if (s1_exp < 8'd116)
                s2_twice <= 25'd0;
            else if (s1_exp >= 8'd141 || av_twice > 34'd19998000)
                s2_twice <= 25'd19998000;
            else
                s2_twice <= av_twice[24:0];
        end else begin
            if (s1_exp < 8'd126)
                s2_twice <= 25'd0;
            else if (s1_exp >= 8'd151 || r_twice > 25'd19998000)
                s2_twice <= 25'd19998000;
            else
                s2_twice <= r_twice;
        end

        // 第三级启动下一轮 BCD 转换，同时用上一轮的转换结果更新显示。
        if (remaining == 5'd0) begin
            conv_mode <= s2_mode;
            conv_sign <= s2_sign && (whole >= 24'd5);
            // 负增益的绝对值小于 0.005 时，直接显示 0.000，避免显示负零。
            binary    <= (s2_sign && whole < 24'd5) ? 24'd0 : biased;
            remaining <= 5'd24;
            bcd       <= 28'd0;

            if (!done) begin
                digits  <= 16'hffff;
                dp_mask <= 4'b0000;
            end else if (conv_mode == 2'd0) begin
                // 周期数按四位整数显示，超过上限时显示 9999。
                digits  <= (|bcd[27:16]) ? 16'h9999 : bcd[15:0];
                dp_mask <= 4'b0000;
            end else if (status != 2'd0) begin
                // 截止区显示 1---，饱和区显示 2---。
                digits  <= {2'b00, status, 12'hfff};
                dp_mask <= 4'b0000;
            end else if (conv_mode == 2'd1 && conv_sign) begin
                // 负增益的最左一位显示负号，其余三位显示数值。
                if (d6 != 4'd0) begin
                    digits  <= 16'hf999;        // 超出负增益量程，固定显示 -999
                    dp_mask <= 4'b0000;
                end else if (d5 != 4'd0) begin
                    digits  <= {4'hf, d5, d4, d3}; // 三位整数，例如 -123
                    dp_mask <= 4'b0000;
                end else if (d4 != 4'd0) begin
                    digits  <= {4'hf, d4, d3, d2}; // 保留一位小数，例如 -87.2
                    dp_mask <= 4'b0010;
                end else begin
                    digits  <= {4'hf, d3, d2, d1}; // 保留两位小数，例如 -1.86
                    dp_mask <= 4'b0100;
                end
            end else begin
                // 非负增益和电阻可使用全部四位，根据进位后的最高非零位选择小数点位置。
                if (d6 != 4'd0) begin
                    digits  <= {d6, d5, d4, d3}; // 四位整数，例如 1234
                    dp_mask <= 4'b0000;
                end else if (d5 != 4'd0) begin
                    digits  <= {d5, d4, d3, d2}; // 保留一位小数，例如 152.4
                    dp_mask <= 4'b0010;
                end else if (d4 != 4'd0) begin
                    digits  <= {d4, d3, d2, d1}; // 保留两位小数，例如 12.35
                    dp_mask <= 4'b0100;
                end else begin
                    digits  <= {d3, d2, d1, d0}; // 保留三位小数，例如 0.985
                    dp_mask <= 4'b1000;
                end
            end
        end else begin
            binary    <= binary << 1;
            bcd       <= {adjusted[26:0], binary[23]};
            remaining <= remaining - 1'b1;
        end
    end

    wire [1:0] active_digit = scan[16:15];
    assign an = ~(4'b0001 << active_digit);
    assign dp = ~dp_mask[active_digit]; // Basys3 的小数点低电平有效，因此将掩码取反

    always @* case (digits[active_digit*4 +: 4])
        4'd0: seg = 7'h40;
        4'd1: seg = 7'h79;
        4'd2: seg = 7'h24;
        4'd3: seg = 7'h30;
        4'd4: seg = 7'h19;
        4'd5: seg = 7'h12;
        4'd6: seg = 7'h02;
        4'd7: seg = 7'h78;
        4'd8: seg = 7'h00;
        4'd9: seg = 7'h10;
        default: seg = 7'h3f; // 只点亮中间横段，显示短横线或负号
    endcase
endmodule
