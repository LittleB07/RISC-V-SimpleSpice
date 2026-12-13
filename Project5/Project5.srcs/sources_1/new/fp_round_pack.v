`timescale 1ns / 1ps

module fp_round_pack (
    input  wire              sign_in,
    input  wire signed [9:0] exp_in,   // 规格化后的移码阶码
    input  wire       [23:0] mant_in,  // 规格化后的尾数，mant_in[23] == 1
    input  wire              g_in, s_in,
    output reg        [31:0] fp_out
);
    wire round_up = g_in && ( s_in | mant_in[0]);
    wire [24:0] mant_round = {1'b0, mant_in} + {24'd0, round_up};
    wire signed [9:0] exp_final  = mant_round[24] ? (exp_in + 10'sd1) : exp_in;
    wire [22:0] frac_final = mant_round[24] ? mant_round[23:1] : mant_round[22:0];
    always @(*) begin
        if (exp_final >= 10'sd255)
            fp_out = {sign_in, 8'hFF, 23'd0};               // 上溢 -> Inf
        else if (exp_final <= 10'sd0)
            fp_out = {sign_in, 31'd0};                      // 下溢 -> 0
        else
            fp_out = {sign_in, exp_final[7:0], frac_final}; // 正常正规数
    end
endmodule