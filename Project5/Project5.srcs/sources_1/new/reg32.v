`timescale 1ns / 1ps
// 创建时间 2026/10/28 11:56:19
// 模块名称 reg32
// 版本 0.01，创建文件。

// 在时钟上升沿保存指令地址或运算结果等 32 位数据。复位或清除时输出零，平时接收输入。
module reg32(
input clk,reset,flush,input[31:0]in,output reg [31:0]out
    );
    always@(posedge clk)
       if(reset|flush)out<=0;
        else out<=in;
endmodule
