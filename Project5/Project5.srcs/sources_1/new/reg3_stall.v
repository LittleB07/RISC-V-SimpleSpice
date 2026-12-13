`timescale 1ns / 1ps
// 创建时间 2026/11/25 20:03:19
// 模块名称 reg3_stall
// 版本 0.01，创建文件。

// 在时钟上升沿保存读取内存的方式等 3 位控制信号。复位或清除时输出零，暂停时保持原值。
module reg3_stall(
input clk,reset,stall,flush,input[2:0]in,output reg [2:0]out
    );
    always@(posedge clk)
        
        begin 
            if(reset|flush)out<=0;
            else if(!stall)out<=in;
        end
endmodule
