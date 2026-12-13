`timescale 1ns/1ps
// 浮点除法。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_fdiv #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(15)) c();
    task run;
        begin
            c.prepare("fdiv");
            c.set_x(1, 32'h3f800000);
            c.set_x(2, 32'h40400000);
            c.set_x(3, 32'h00000001);
            c.FDIV_S(5, 1, 2, 0);
            c.ADDI(10, 5, 0);  // 紧接多周期指令，检查结果能否立即使用。
            c.FDIV_S(6, 1, 3, 7);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
