`timescale 1ns/1ps
// 直接和间接跳转。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_jump #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(9)) c();
    task run;
        begin
            c.prepare("jump");
            c.set_x(1, 32'h00000015);
            c.JAL(5, 8);
            c.ADDI(28, 0, 1);
            c.JALR(6, 1, 0);
            c.ADDI(29, 0, 1);
            c.ADDI(30, 0, 1);
            c.ADDI(7, 0, 7);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
