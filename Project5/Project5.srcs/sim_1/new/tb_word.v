`timescale 1ns/1ps
// 字访存与加法。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_word #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(0)) c();
    task run;
        begin
            c.prepare("word");
            c.set_x(1, 32'h00000007);
            c.set_x(2, 32'h00000005);
            c.ADD(3, 1, 2);
            c.SW(3, 0, 256);
            c.LW(4, 0, 256);
            c.ADDI(5, 4, 0);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
