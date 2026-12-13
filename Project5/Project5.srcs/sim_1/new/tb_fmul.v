`timescale 1ns/1ps
// 浮点乘法。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_fmul #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(14)) c();
    task run;
        begin
            c.prepare("fmul");
            c.set_x(1, 32'h3fc00000);
            c.set_x(2, 32'h40000000);
            c.set_x(3, 32'hbfc00000);
            c.FMUL_S(5, 1, 2, 0);
            c.FMUL_S(6, 3, 2, 7);
            c.ADDI(10, 6, 0);  // 紧接多周期指令，检查结果能否立即使用。
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
