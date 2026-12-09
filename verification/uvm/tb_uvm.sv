`timescale 1ns/1ps
`include "xlnx_uvm_package.sv"
`include "uvm_macros.svh"

interface cpu_bus(input wire clk);
    bit reset = 1, install, collect;
    logic [31:0] rom[12], initial_word;
    wire [31:0] pc, wb_pc, wb_value, addr, store_data, word_before, word_after, word_at_base;
    wire [3:0] lanes;
    wire [4:0] rd;
    wire wb, load_en, store_en, at_end;
    wire exec_wait, fp_start, fp_done;
    wire [31:0] exec_pc, decode_word;
    wire [31:0] regs[32];
    bit div_start;
    bit [31:0] dividend, divisor;
    wire div_busy, div_done;
    wire [31:0] quotient, remainder;
endinterface

`include "cpu_test.svh"

module tb_uvm;
    import uvm_pkg::*;
    import cpu_tests::*;
    bit clk;
    always #5 clk = ~clk;
    cpu_bus bus(clk);
    top #(.BOARD_INPUT(0)) dut(.clk(clk), .reset(bus.reset), .sw(9'd0), .seg(), .an(), .led());
    divider unit_div(.clk(clk), .reset(bus.reset), .start(bus.div_start), .busy(bus.div_busy),
        .done(bus.div_done), .quotient(bus.dividend), .divisor(bus.divisor),
        .result(bus.quotient), .remainder(bus.remainder));

    // 复位期间装入测试程序。每个用例通过指令设置寄存器里的操作数。
    always @(posedge clk) if (bus.install) begin
        for (int i=0; i<12; i++) dut.imem.RAM[i] = bus.rom[i];
        for (int i=12; i<16; i++) dut.imem.RAM[i] = 32'h00000013;
        dut.dmem.RAM[63] = 32'h12345678;
        dut.dmem.RAM[64] = bus.initial_word;
        dut.dmem.RAM[65] = 32'h87654321;
    end

    assign bus.pc = dut.pc;
    assign bus.wb = dut.dp.regwriteW;
    assign bus.wb_pc = dut.dp.PCplus4W - 4;
    assign bus.rd = dut.dp.RdW;
    assign bus.wb_value = dut.dp.resultW;
    assign bus.load_en = dut.dp.regwriteM && dut.dp.resultsrcM == 2'b01;
    assign bus.store_en = dut.ram_write_en;
    assign bus.addr = dut.data_addr;
    assign bus.lanes = dut.dmem.byte_en;
    assign bus.store_data = dut.writedata;
    assign bus.word_before = dut.dmem.RAM[63];
    assign bus.word_at_base = dut.dmem.RAM[64];
    assign bus.word_after = dut.dmem.RAM[65];
    assign bus.at_end = dut.dp.PCE == 44 && dut.dp.jumpE && dut.dp.PCtargetE == 44;
    assign bus.exec_pc = dut.dp.PCE;
    assign bus.decode_word = dut.dp.instrD;
    assign bus.exec_wait = dut.dp.stallE;
`ifdef PROJECT_FLOAT
    assign bus.fp_start = dut.dp.alu.fp_add_start || dut.dp.alu.fp_mul_start || dut.dp.alu.fp_div_start;
    assign bus.fp_done = dut.dp.alu.fp_done;
`else
    assign bus.fp_start = 1'b0;
    assign bus.fp_done = 1'b0;
`endif
    for (genvar i=0; i<32; i++) assign bus.regs[i] = dut.dp.regf.RAM[i];

    initial begin
        uvm_config_db#(virtual cpu_bus)::set(null, "*", "bus", bus);
        if ($test$plusargs("DIVIDER_UNIT")) run_test("divider_test");
        else run_test("cpu_test");
    end
endmodule
