`timescale 1ns/1ps
// 有符号和无符号比较。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_compare #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(6)) c();
    task run;
        begin
            c.prepare("compare");
            c.set_x(1, 32'hffffffff);
            c.set_x(2, 32'h00000001);
            c.SLT(5, 1, 2);
            c.SLTU(6, 1, 2);
            c.SLTI(7, 1, 1);
            c.SLTIU(8, 1, 1);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
