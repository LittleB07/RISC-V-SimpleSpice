`timescale 1ns/1ps
// 浮点加法。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_fadd #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(12)) c();
    task run;
        begin
            c.prepare("fadd");
            c.set_x(1, 32'h3fc00000);
            c.set_x(2, 32'h40000000);
            c.set_x(3, 32'h3f800000);
            c.set_x(4, 32'h33800000);
            c.FADD_S(5, 1, 2, 0);
            c.FADD_S(6, 3, 4, 7);
            c.ADDI(10, 6, 0);  // 紧接多周期指令，检查结果能否立即使用。
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
