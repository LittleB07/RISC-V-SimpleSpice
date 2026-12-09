# 记录取指、写回、访存及独立除法器端口，供 Vivado 离线查看。
foreach signal {
    clk reset pc wb_pc wb rd wb_value load_en store_en addr lanes store_data
    word_at_base at_end exec_pc decode_word exec_wait fp_start fp_done
    div_start div_busy div_done dividend divisor quotient remainder
} {
    log_wave /tb_uvm/bus/$signal
}
run all
quit
