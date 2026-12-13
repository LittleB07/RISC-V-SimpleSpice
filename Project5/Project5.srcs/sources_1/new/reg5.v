`timescale 1ns / 1ps
// 创建时间 2026/10/28 14:06:26
// 模块名称 reg5
// 版本 0.01，创建文件。

// 在时钟上升沿保存目的寄存器编号等 5 位信号。复位或清除时输出零，平时接收输入。
module reg5(input clk,reset,flush,input [4:0]in,output reg[4:0]out
    );
    always@(posedge clk)
        if(reset|flush)out<=0;
        else out<=in;
endmodule
