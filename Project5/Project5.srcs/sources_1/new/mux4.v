`timescale 1ns / 1ps
// 创建时间 2026/11/04 22:21:57
// 模块名称 mux4
// 版本 0.01，创建文件。

// 写回级用它在四个值中选择一个，依次为运算结果、内存读数、PC+4 和高位立即数相关结果。
module mux4(
input [31:0]A,B,C,D,input [1:0]s,output reg [31:0]d
    );
    always@(*)
        case(s)
            2'b00:d=A;
            2'b01:d=B;
            2'b10:d=C;
            2'b11:d=D;
        endcase
endmodule
