`timescale 1ns / 1ps
// 创建时间 2026/11/25 20:02:01
// 模块名称 reg1_stall
// 版本 0.01，创建文件。
// 在时钟上升沿保存写入使能等单个位的控制信号。复位或清除时输出零，暂停时保持原值。
module reg1_stall(
input clk,reset,stall,flush,input in,output reg out
    );
    always@(posedge clk)
        
        begin 
            if(reset|flush)out<=0;
            else if(!stall)out<=in;
        end
endmodule