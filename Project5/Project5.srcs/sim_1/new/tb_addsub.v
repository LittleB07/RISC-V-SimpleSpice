`timescale 1ns/1ps
// 算术运算与连续前递。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_addsub #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(3)) c();
    task run;
        begin
            c.prepare("addsub");
            c.set_x(1, 32'h00000007);
            c.set_x(2, 32'h00000005);
            c.ADD(3, 1, 2);
            c.SUB(4, 3, 2);
            c.ADDI(5, 4, -8);
            c.ADDI(0, 1, 5);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
