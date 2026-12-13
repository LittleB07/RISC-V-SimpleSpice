`timescale 1ns/1ps
module tb_classroom;
    tb_word #(.STANDALONE(0)) word_test();
    tb_byte #(.STANDALONE(0)) byte_test();
    tb_half #(.STANDALONE(0)) half_test();
    tb_addsub #(.STANDALONE(0)) addsub_test();
    tb_logic #(.STANDALONE(0)) logic_test();
    tb_shift #(.STANDALONE(0)) shift_test();
    tb_compare #(.STANDALONE(0)) compare_test();
    tb_upper #(.STANDALONE(0)) upper_test();
    tb_branch #(.STANDALONE(0)) branch_test();
    tb_jump #(.STANDALONE(0)) jump_test();
    tb_mul #(.STANDALONE(0)) mul_test();
    tb_div #(.STANDALONE(0)) div_test();
    tb_fadd #(.STANDALONE(0)) fadd_test();
    tb_fsub #(.STANDALONE(0)) fsub_test();
    tb_fmul #(.STANDALONE(0)) fmul_test();
    tb_fdiv #(.STANDALONE(0)) fdiv_test();
    initial begin
        word_test.run;
        byte_test.run;
        half_test.run;
        addsub_test.run;
        logic_test.run;
        shift_test.run;
        compare_test.run;
        upper_test.run;
        branch_test.run;
        jump_test.run;
        mul_test.run;
        div_test.run;
        fadd_test.run;
        fsub_test.run;
        fmul_test.run;
        fdiv_test.run;
        $display("ALL_TESTBENCHES_COMPLETED");
        $finish;
    end
endmodule
