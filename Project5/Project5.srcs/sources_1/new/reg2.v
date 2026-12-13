`timescale 1ns / 1ps
// 创建时间 2026/10/28 11:56:10
// 模块名称 reg2
// 版本 0.01，创建文件。

// 在时钟上升沿保存写回来源等 2 位控制信号。复位或清除时输出零，平时接收输入。
module reg2(
input clk,reset,flush,input [1:0]in,output reg[1:0]out
    );
    always@(posedge clk)
        if(reset|flush)out<=0;
        else out<=in;
endmodule
