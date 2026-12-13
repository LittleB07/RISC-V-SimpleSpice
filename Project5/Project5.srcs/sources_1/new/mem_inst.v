`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 mem_inst
// 版本 0.01，创建文件。

module mem_inst(
input [31:0]addr,output [31:0]inst
    );
    reg [31:0]RAM[1023:0];// 指令存储器有 1024 项，每项 4 字节。
    initial begin
        // 每个十六进制数表示一条指令。PC 的单位是字节，例如 PC=4 时读取 RAM[1]。
        $readmemh("riscvtest.txt",RAM);
        
    end
    assign inst=RAM[addr[31:2]];
endmodule
