`timescale 1ns / 1ps
// 创建时间 2026/10/28 12:25:57
// 模块名称 reg32_stall
// 版本 0.01，创建文件。

// 在时钟上升沿保存指令地址或运算结果等 32 位数据。复位或清除时输出零，暂停时保持原值。
module reg32_stall(
input clk,reset,stall,flush,input[31:0]in,output reg [31:0]out
    );
    always@(posedge clk)
        
        begin 
            if(reset|flush)out<=0;
            else if(!stall)out<=in;
        end
endmodule
