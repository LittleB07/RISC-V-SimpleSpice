`timescale 1ns/1ps
// Extend file I/O around the original 13-input, 19-output regression bench.
module tb_spice_nonce;
    tb_simple_spice legacy();
    integer fd;
    initial begin
        #2;
        $readmemh("nonce.hex",legacy.dut.dmem.RAM,77,77);
        @(posedge legacy.done);
        fd=$fopen("signature.hex","w");
        if(!fd) $fatal(1,"Cannot write signature");
        $fdisplay(fd,"%08h",legacy.dut.dmem.RAM[147]);
        $fclose(fd);
    end
    integer parameter_reads = 0, nonce_reads = 0;
    integer adds = 0, subs = 0, muls = 0, divs = 0;
    always @(posedge legacy.clk) begin
        if (!legacy.reset) begin
            if (legacy.dut.dp.regwriteM && legacy.dut.dp.resultsrcM == 2'b01) begin
                if ($isunknown(legacy.dut.data_addr))
                    $fatal(1, "Unknown address on CPU load");
                if (legacy.dut.data_addr >= 'h100 && legacy.dut.data_addr < 'h134)
                    parameter_reads = parameter_reads + 1;
                if (legacy.dut.data_addr == 'h134)
                    nonce_reads = nonce_reads + 1;
            end
            if (legacy.dut.dp.alu.fp_add_start) begin
                if (legacy.dut.dp.alu.ALUcontrol == 5'b10011) subs = subs + 1;
                else adds = adds + 1;
            end
            if (legacy.dut.dp.alu.fp_mul_start) muls = muls + 1;
            if (legacy.dut.dp.alu.fp_div_start) divs = divs + 1;
        end
    end
    always @(posedge legacy.done)
        $display("IMAGE_TRACE params=%0d nonce=%0d add=%0d sub=%0d mul=%0d div=%0d",
                 parameter_reads, nonce_reads, adds, subs, muls, divs);

endmodule
