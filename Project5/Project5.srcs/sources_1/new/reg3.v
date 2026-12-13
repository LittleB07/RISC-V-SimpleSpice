`timescale 1ns / 1ps
// 创建时间 2026/11/04 10:23:30
// 模块名称 reg3
// 版本 0.01，创建文件。

// 在时钟上升沿保存读取内存的方式等 3 位控制信号。复位或清除时输出零，平时接收输入。
module reg3(
input clk,reset,flush,input [2:0]in,output reg[2:0]out
    );
    always@(posedge clk)
        if(reset|flush)out<=0;
        else out<=in;
endmodule
