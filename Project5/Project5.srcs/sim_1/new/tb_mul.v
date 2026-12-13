`timescale 1ns/1ps
// 整数乘法。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_mul #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(10)) c();
    task run;
        begin
            c.prepare("mul");
            c.set_x(1, 32'hfffffffe);
            c.set_x(2, 32'hfffffffd);
            c.MUL(5, 1, 2);
            c.MULH(6, 1, 2);
            c.MULHSU(7, 1, 2);
            c.MULHU(8, 1, 2);
            c.ADDI(10, 8, 0);  // 紧接多周期指令，检查结果能否立即使用。
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
