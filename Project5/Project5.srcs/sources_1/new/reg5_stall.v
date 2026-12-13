`timescale 1ns / 1ps
// 创建时间 2026/11/25 20:03:19
// 模块名称 reg5_stall
// 版本 0.01，创建文件。
// 在时钟上升沿保存目的寄存器编号等 5 位信号。复位或清除时输出零，暂停时保持原值。
module reg5_stall(
input clk,reset,stall,flush,input[4:0]in,output reg [4:0]out
    );
    always@(posedge clk)
        
        begin 
            if(reset|flush)out<=0;
            else if(!stall)out<=in;
        end
endmodule