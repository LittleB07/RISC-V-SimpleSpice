`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2026/12/02 13:34:47
// Design Name: 
// Module Name: tb_sw16
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

`timescale 1ns/1ps

module tb_sw16;
    reg clk = 0;
    reg reset = 1;
    wire led;
    wire [6:0] seg;
    wire [3:0] an;

    top dut (
        .clk(clk), .reset(reset), .sw(9'd0),
        .seg(seg), .an(an), .led(led)
    );

    always #5 clk = ~clk;

    reg [31:0] a [0:255];
    reg [31:0] b [0:255];
    reg [31:0] state, expected, actual;
    integer i, j, k, cycles, errors;

    initial begin
        // 等 mem_inst 自己的初始化完成，再装入矩阵乘法镜像
        #1;
        $readmemh("C:/Users/49166/Desktop/riscv_cpu/software/sw16_riscvtest.txt",
                  dut.imem.RAM);

        // 在 testbench 里独立生成输入，运算按 32 位回绕
        state = 32'd1;
        for (i = 0; i < 256; i = i + 1) begin
            state = state * 32'd1664525 + 32'd1013904223;
            a[i] = (state >> 24) - 32'd128;
            state = state * 32'd1664525 + 32'd1013904223;
            b[i] = (state >> 24) - 32'd128;
        end

        repeat (4) @(negedge clk);
        reset = 0;
        cycles = 0;
        while (led !== 1'b1 && cycles < 2000000) begin
            @(negedge clk);
            cycles = cycles + 1;
        end
        if (led !== 1'b1)
            $fatal(1, "TIMEOUT: PC=%h", dut.pc);

        // 用普通三重循环，逐元素核对 CPU 写进 RAM 的 C 矩阵
        errors = 0;
        for (i = 0; i < 16; i = i + 1) begin
            for (j = 0; j < 16; j = j + 1) begin
                expected = 0;
                for (k = 0; k < 16; k = k + 1)
                    expected = expected + a[i*16+k] * b[k*16+j];

                actual = dut.dmem.RAM[520 + i*16 + j];
                if (actual !== expected) begin
                    if (errors < 5)
                        $display("C[%0d][%0d] expected=%h actual=%h",
                                 i, j, expected, actual);
                    errors = errors + 1;
                end
            end
        end

        if (errors != 0 || dut.dmem.RAM[2] !== 32'd1)
            $fatal(1, "FAIL: mismatches=%0d CPU_status=%h",
                   errors, dut.dmem.RAM[2]);

        $display("PASS: all 256 matrix elements match. cycles=%0d", cycles);
        $finish;
    end
endmodule