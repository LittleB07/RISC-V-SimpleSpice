`timescale 1ns / 1ps
// 创建时间 2026/10/28 11:56:10
// 模块名称 reg1
// 版本 0.01，创建文件。

// 在时钟上升沿保存写入使能等单个位的控制信号。复位或清除时输出零，平时接收输入。
module reg1(
input clk,reset,flush,in,output reg out 
    );
    always@(posedge clk)
        if(reset|flush)out<=0;
        else out<=in;
endmodule
