`timescale 1ns/1ps
// 高位立即数。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_upper #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(7)) c();
    task run;
        begin
            c.prepare("upper");
            c.LUI(5, 20'habcde);
            c.AUIPC(6, 20'h2);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
