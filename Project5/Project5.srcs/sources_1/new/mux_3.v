`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 mux_3
// 版本 0.01，创建文件。

// 三选一选择器。sel 为 00、01、10 时分别输出 A、B、C，其他情况输出零。
module mux_3(
input [31:0]A,B,C,input [1:0]sel,output reg[31:0]Y
    );
always@(*)
    case(sel)
        2'b00:Y=A;
        2'b01:Y=B;
        2'b10:Y=C;
        default:Y=32'b0;
    endcase
endmodule
