`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 mux_2
// 版本 0.01，创建文件。

// 二选一选择器。sel 为 0 时输出 A，为 1 时输出 B。取指级用它选择下一个 PC。
module mux_2(
input [31:0]A,B,input sel,output [31:0]Y
    );
    assign Y=sel?B:A;
endmodule
