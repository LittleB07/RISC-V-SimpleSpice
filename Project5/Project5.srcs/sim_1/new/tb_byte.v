`timescale 1ns/1ps
// 字节存取。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_byte #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(1)) c();
    task run;
        begin
            c.prepare("byte");
            c.set_x(1, 32'h12345682);
            c.SB(1, 0, 259);
            c.LB(5, 0, 259);
            c.LBU(6, 0, 259);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
