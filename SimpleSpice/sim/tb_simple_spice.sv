`timescale 1ns/1ps
module tb_simple_spice;
    reg clk=0, reset=1;
    wire done;
    top #(.BOARD_INPUT(0)) dut(.clk(clk), .reset(reset), .sw(9'b0),
                                .seg(), .an(), .led(done));
    always #5 clk = ~clk;
    integer i, fd, cycles;
    initial begin
        #1;
        // Only the isolated simulation directory contains these runtime files.
        $readmemh("simple_spice_riscvtest.txt", dut.imem.RAM, 0, 1023);
        $readmemh("spice_input.hex", dut.dmem.RAM, 64, 76);
        repeat (3) @(negedge clk);
        reset=0;
        cycles=0;
        while (done !== 1 && cycles < 50000) begin
            @(posedge clk);
            cycles=cycles+1;
            #1;
        end
        if (done !== 1 || dut.dmem.RAM[5] !== 32'h600d ||
            dut.elapsed_cycles !== cycles)
            $fatal(1, "CPU timeout or completion mismatch after %0d cycles", cycles);
        fd=$fopen("spice_output.txt","w");
        if (!fd) $fatal(1,"Cannot open result file");
        $fdisplay(fd,"%0d",cycles);
        for (i=128; i<147; i=i+1) $fdisplay(fd,"%08h",dut.dmem.RAM[i]);
        $fclose(fd);
        $display("SIMPLE_SPICE_DONE cycles=%0d",cycles);
        $finish;
    end
endmodule
