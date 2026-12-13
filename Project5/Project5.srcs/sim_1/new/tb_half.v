`timescale 1ns/1ps
// 半字存取。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_half #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(2)) c();
    task run;
        begin
            c.prepare("half");
            c.set_x(1, 32'h12348234);
            c.SH(1, 0, 258);
            c.LH(5, 0, 258);
            c.LHU(6, 0, 258);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
