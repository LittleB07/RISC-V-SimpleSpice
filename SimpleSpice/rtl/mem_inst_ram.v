`timescale 1ns / 1ps
// Writable 4 KB instruction memory for UART dynamic image loading.
// Synchronous write during cpu_reset==1; combinational read preserves
// the 5-stage pipeline single-cycle fetch timing (inferred as LUTRAM on Artix-7).
module mem_inst_ram (
    input         clk,
    input         we,
    input  [9:0]  waddr,
    input  [31:0] wdata,
    input  [31:0] addr,
    output [31:0] inst
);
    reg [31:0] RAM [0:1023];

    initial begin
        $readmemh("riscvtest.txt", RAM);
    end

    always @(posedge clk) begin
        if (we)
            RAM[waddr] <= wdata;
    end

    assign inst = RAM[addr[11:2]];
endmodule
