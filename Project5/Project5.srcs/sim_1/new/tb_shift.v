`timescale 1ns/1ps
// 逻辑移位与算术移位。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_shift #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(5)) c();
    task run;
        begin
            c.prepare("shift");
            c.set_x(1, 32'h80000008);
            c.set_x(2, 32'h00000002);
            c.set_x(3, 32'h00000021);
            c.SLL(5, 1, 2);
            c.SRL(6, 1, 2);
            c.SRA(7, 1, 2);
            c.SLLI(8, 1, 2);
            c.SRLI(9, 1, 2);
            c.SRAI(10, 1, 2);
            c.SLL(11, 1, 3);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
