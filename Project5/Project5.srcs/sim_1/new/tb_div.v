`timescale 1ns/1ps
// 整数除法与取余。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_div #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(11)) c();
    task run;
        begin
            c.prepare("div");
            c.set_x(1, 32'hfffffff9);
            c.set_x(2, 32'h00000003);
            c.set_x(3, 32'h00000011);
            c.DIV(5, 1, 2);
            c.ADDI(10, 5, 0);  // 紧接多周期指令，检查结果能否立即使用。
            c.DIVU(6, 3, 2);
            c.REM(7, 1, 2);
            c.REMU(8, 3, 2);
            c.REMU(9, 3, 0);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
