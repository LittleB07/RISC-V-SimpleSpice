`timescale 1ns/1ps
// 条件分支。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_branch #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(8)) c();
    task run;
        begin
            c.prepare("branch");
            c.set_x(1, 32'hffffffff);
            c.set_x(2, 32'h00000001);
            c.BEQ(1, 1, 8);
            c.ADDI(10, 0, 1);
            c.BEQ(1, 2, 8);
            c.ADDI(11, 0, 2);
            c.BNE(1, 1, 8);
            c.ADDI(12, 0, 3);
            c.BNE(1, 2, 8);
            c.ADDI(13, 0, 4);
            c.BLT(1, 1, 8);
            c.ADDI(14, 0, 5);
            c.BLT(1, 2, 8);
            c.ADDI(15, 0, 6);
            c.BGE(1, 1, 8);
            c.ADDI(16, 0, 7);
            c.BGE(1, 2, 8);
            c.ADDI(17, 0, 8);
            c.BLTU(1, 1, 8);
            c.ADDI(18, 0, 9);
            c.BLTU(2, 1, 8);
            c.ADDI(19, 0, 10);
            c.BGEU(1, 1, 8);
            c.ADDI(20, 0, 11);
            c.BGEU(2, 1, 8);
            c.ADDI(21, 0, 12);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
