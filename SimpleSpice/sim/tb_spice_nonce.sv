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
endmodule
