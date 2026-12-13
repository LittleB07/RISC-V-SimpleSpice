`timescale 1ns/1ps
// 按位逻辑。set_x 给出输入，下面按执行顺序写入测试指令。
module tb_logic #(parameter STANDALONE=1) ();
    classroom_cpu #(.GROUP(4)) c();
    task run;
        begin
            c.prepare("logic");
            c.set_x(1, 32'h00000053);
            c.set_x(2, 32'h00000035);
            c.AND(5, 1, 2);
            c.OR(6, 1, 2);
            c.XOR(7, 1, 2);
            c.ANDI(8, 1, 53);
            c.ORI(9, 1, 48);
            c.XORI(10, 1, -1);
            c.execute_program;
        end
    endtask
    initial if (STANDALONE) begin run; $finish; end
endmodule
