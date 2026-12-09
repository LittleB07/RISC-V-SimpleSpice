`timescale 1ns/1ps
// 逐指令回归测试，仿真顶层名为 tb_all。
// 测试预置指令内存和数据内存，通用寄存器由各用例中的指令赋值。
// 每个用例依次复位、装入指令、运行并检查结果。
// 复位后，测试会覆盖 mem_inst 在仿真开始时载入的指令。
// 这些用例检查选定输入下的执行结果。
module tb_all;
reg clk=0, reset=1;
wire [31:0] pc,addr,wdata;
wire we;
integer errors=0, checks=0, cases_run=0, before_errors, stalls=0, writes=0;
integer i,k;
reg running=0;
reg [8*80-1:0] test_name;
top #(.BOARD_INPUT(0)) dut(.clk(clk), .reset(reset), .sw(9'b0), .seg(), .an(), .seg_dp(), .led());
assign pc = dut.pc;
assign addr = dut.data_addr;
assign wdata = dut.writedata;
assign we = dut.ram_write_en;
always #5 clk=~clk;
always @(posedge clk) if(running && !reset) begin
 if(dut.dp.stallF===1'b1) stalls=stalls+1;
 if(we===1'b1) writes=writes+1;
 if((^pc)===1'bx) begin errors=errors+1; $display("FAIL %s unknown PC",test_name); end
end
task prepare;
input [8*80-1:0] name;
begin
 @(negedge clk); #1; reset=1; running=0; test_name=name; before_errors=errors;
 repeat(3) @(posedge clk); #1;
 if(pc!==0 || we!==0) begin errors=errors+1;$display("FAIL reset %s",name);end
 for(i=0;i<1024;i=i+1) begin dut.imem.RAM[i]=32'h00000013;dut.dmem.RAM[i]=32'ha5a5a5a5;end
 stalls=0; writes=0;
end endtask
task execute;
input integer last;
begin
 dut.imem.RAM[last]=32'h0000006f;
 @(negedge clk);#1;reset=0;running=1;
 repeat(120) @(posedge clk);
 @(negedge clk);#1;running=0;
 if((^pc)===1'bx || pc<last*4 || pc>last*4+8 || pc[1:0]!=0) begin errors=errors+1;$display("FAIL %s final PC=%h",test_name,pc);end
end endtask
task check_reg;
input integer n;input [31:0] expected;
begin checks=checks+1;
 if(dut.dp.regf.RAM[n]!==expected)begin errors=errors+1;$display("FAIL %s x%0d got=%h expected=%h",test_name,n,dut.dp.regf.RAM[n],expected);end
end endtask
task check_mem;
input integer n;input [31:0] expected;
begin checks=checks+1;
 if(dut.dmem.RAM[n]!==expected)begin errors=errors+1;$display("FAIL %s RAM[%0d] got=%h expected=%h",test_name,n,dut.dmem.RAM[n],expected);end
end endtask
initial begin

// 用例 1，ADD 两个寄存器相加
// 前四条指令把 x1 设为 0x80000001，把 x2 设为 31。第五条执行 ADD x3, x1, x2，所以检查 x3 是否等于 0x80000020。
prepare("001 ADD");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h002081b3;
execute(5);
check_reg(3,32'h80000020);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 2，ADD 两个寄存器相加
prepare("002 ADD");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h002081b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 3，ADD 两个寄存器相加
prepare("003 ADD");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h002081b3;
execute(5);
check_reg(3,32'h9be02467);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 4，SUB 两个寄存器相减
prepare("004 SUB");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h402081b3;
execute(5);
check_reg(3,32'h7fffffe2);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 5，SUB 两个寄存器相减
prepare("005 SUB");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h402081b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 6，SUB 两个寄存器相减
prepare("006 SUB");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h402081b3;
execute(5);
check_reg(3,32'h88888889);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 7，SLL 逻辑左移
prepare("007 SLL");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h002091b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 8，SLL 逻辑左移
prepare("008 SLL");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h002091b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 9，SLL 逻辑左移
prepare("009 SLL");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h002091b3;
execute(5);
check_reg(3,32'h2b3c0000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 10，SLT 按有符号数比较，小于时写入 1
prepare("010 SLT");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h0020a1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 11，SLT 按有符号数比较，小于时写入 1
prepare("011 SLT");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0020a1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 12，SLT 按有符号数比较，小于时写入 1
prepare("012 SLT");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h0020a1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 13，SLTU 按无符号数比较，小于时写入 1
prepare("013 SLTU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h0020b1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 14，SLTU 按无符号数比较，小于时写入 1
prepare("014 SLTU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0020b1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 15，SLTU 按无符号数比较，小于时写入 1
prepare("015 SLTU");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h0020b1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 16，XOR 按位异或
prepare("016 XOR");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h0020c1b3;
execute(5);
check_reg(3,32'h8000001e);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 17，XOR 按位异或
prepare("017 XOR");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0020c1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 18，XOR 按位异或
prepare("018 XOR");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h0020c1b3;
execute(5);
check_reg(3,32'h9b9f9b97);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 19，SRL 逻辑右移，左侧补零
prepare("019 SRL");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h0020d1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 20，SRL 逻辑右移，左侧补零
prepare("020 SRL");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0020d1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 21，SRL 逻辑右移，左侧补零
prepare("021 SRL");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h0020d1b3;
execute(5);
check_reg(3,32'h00002468);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 22，SRA 算术右移，左侧补符号位
prepare("022 SRA");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h4020d1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 23，SRA 算术右移，左侧补符号位
prepare("023 SRA");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h4020d1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 24，SRA 算术右移，左侧补符号位
prepare("024 SRA");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h4020d1b3;
execute(5);
check_reg(3,32'h00002468);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 25，OR 按位或
prepare("025 OR");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h0020e1b3;
execute(5);
check_reg(3,32'h8000001f);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 26，OR 按位或
prepare("026 OR");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0020e1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 27，OR 按位或
prepare("027 OR");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h0020e1b3;
execute(5);
check_reg(3,32'h9bbfdfff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 28，AND 按位与
prepare("028 AND");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h01f10113;
dut.imem.RAM[4]=32'h0020f1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 29，AND 按位与
prepare("029 AND");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0020f1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 30，AND 按位与
prepare("030 AND");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h89abd137;
dut.imem.RAM[3]=32'hdef10113;
dut.imem.RAM[4]=32'h0020f1b3;
execute(5);
check_reg(3,32'h00204468);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 31，ADDI 寄存器加立即数
prepare("031 ADDI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'hfff08193;
execute(3);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 32，ADDI 寄存器加立即数
prepare("032 ADDI");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h80008193;
execute(3);
check_reg(3,32'h12344e78);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 33，ADDI 寄存器加立即数
prepare("033 ADDI");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h7ff08193;
execute(3);
check_reg(3,32'h000007fe);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 34，SLTI 按有符号数与立即数比较
prepare("034 SLTI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'hfff0a193;
execute(3);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 35，SLTI 按有符号数与立即数比较
prepare("035 SLTI");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h8000a193;
execute(3);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 36，SLTI 按有符号数与立即数比较
prepare("036 SLTI");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h7ff0a193;
execute(3);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 37，SLTIU 将扩展后的立即数按无符号数比较
prepare("037 SLTIU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'hfff0b193;
execute(3);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 38，SLTIU 将扩展后的立即数按无符号数比较
prepare("038 SLTIU");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h8000b193;
execute(3);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 39，SLTIU 将扩展后的立即数按无符号数比较
prepare("039 SLTIU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h7ff0b193;
execute(3);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 40，XORI 与立即数按位异或
prepare("040 XORI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'hfff0c193;
execute(3);
check_reg(3,32'h7ffffffe);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 41，XORI 与立即数按位异或
prepare("041 XORI");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h8000c193;
execute(3);
check_reg(3,32'hedcbae78);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 42，XORI 与立即数按位异或
prepare("042 XORI");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h7ff0c193;
execute(3);
check_reg(3,32'hfffff800);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 43，ORI 与立即数按位相或
prepare("043 ORI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'hfff0e193;
execute(3);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 44，ORI 与立即数按位相或
prepare("044 ORI");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h8000e193;
execute(3);
check_reg(3,32'hfffffe78);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 45，ORI 与立即数按位相或
prepare("045 ORI");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h7ff0e193;
execute(3);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 46，ANDI 与立即数按位相与
prepare("046 ANDI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'hfff0f193;
execute(3);
check_reg(3,32'h80000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 47，ANDI 与立即数按位相与
prepare("047 ANDI");
dut.imem.RAM[0]=32'h123450b7;
dut.imem.RAM[1]=32'h67808093;
dut.imem.RAM[2]=32'h8000f193;
execute(3);
check_reg(3,32'h12345000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 48，ANDI 与立即数按位相与
prepare("048 ANDI");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h7ff0f193;
execute(3);
check_reg(3,32'h000007ff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 49，SLLI 按立即数指定的位数左移
prepare("049 SLLI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00009193;
execute(3);
check_reg(3,32'h80000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 50，SLLI 按立即数指定的位数左移
prepare("050 SLLI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h00109193;
execute(3);
check_reg(3,32'h00000002);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 51，SLLI 按立即数指定的位数左移
prepare("051 SLLI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h01f09193;
execute(3);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 52，SRLI 按立即数指定的位数逻辑右移
prepare("052 SRLI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h0000d193;
execute(3);
check_reg(3,32'h80000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 53，SRLI 按立即数指定的位数逻辑右移
prepare("053 SRLI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h0010d193;
execute(3);
check_reg(3,32'h40000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 54，SRLI 按立即数指定的位数逻辑右移
prepare("054 SRLI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h01f0d193;
execute(3);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 55，SRAI 按立即数指定的位数算术右移
prepare("055 SRAI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h4000d193;
execute(3);
check_reg(3,32'h80000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 56，SRAI 按立即数指定的位数算术右移
prepare("056 SRAI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h4010d193;
execute(3);
check_reg(3,32'hc0000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 57，SRAI 按立即数指定的位数算术右移
prepare("057 SRAI");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00108093;
dut.imem.RAM[2]=32'h41f0d193;
execute(3);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 58，高位立即数与当前指令地址
prepare("058 LUI_AUIPC");
dut.imem.RAM[0]=32'habcde0b7;
dut.imem.RAM[1]=32'h00108113;
dut.imem.RAM[2]=32'h00001197;
dut.imem.RAM[3]=32'h00118213;
execute(4);
check_reg(1,32'habcde000);
check_reg(2,32'habcde001);
check_reg(3,32'h00001008);
check_reg(4,32'h00001009);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 59，MUL 取乘积低 32 位
prepare("059 MUL");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h022081b3;
execute(5);
check_reg(3,32'hffffffeb);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 60，MUL 取乘积低 32 位
prepare("060 MUL");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h022081b3;
execute(5);
check_reg(3,32'hffffffeb);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 61，MUL 取乘积低 32 位
prepare("061 MUL");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h022081b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 62，MUL 取乘积低 32 位
prepare("062 MUL");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h022081b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 63，MUL 取乘积低 32 位
prepare("063 MUL");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h022081b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 64，MULH 两个有符号数相乘，取高 32 位
prepare("064 MULH");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h022091b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 65，MULH 两个有符号数相乘，取高 32 位
prepare("065 MULH");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h022091b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 66，MULH 两个有符号数相乘，取高 32 位
prepare("066 MULH");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h022091b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 67，MULH 两个有符号数相乘，取高 32 位
prepare("067 MULH");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h022091b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 68，MULH 两个有符号数相乘，取高 32 位
prepare("068 MULH");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h022091b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 69，MULHSU 有符号数乘无符号数，取高 32 位
prepare("069 MULHSU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h0220a1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 70，MULHSU 有符号数乘无符号数，取高 32 位
prepare("070 MULHSU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h0220a1b3;
execute(5);
check_reg(3,32'h00000006);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 71，MULHSU 有符号数乘无符号数，取高 32 位
prepare("071 MULHSU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220a1b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 72，MULHSU 有符号数乘无符号数，取高 32 位
prepare("072 MULHSU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0220a1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 73，MULHSU 有符号数乘无符号数，取高 32 位
prepare("073 MULHSU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220a1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 74，MULHU 两个无符号数相乘，取高 32 位
prepare("074 MULHU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h0220b1b3;
execute(5);
check_reg(3,32'h00000002);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 75，MULHU 两个无符号数相乘，取高 32 位
prepare("075 MULHU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h0220b1b3;
execute(5);
check_reg(3,32'h00000006);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 76，MULHU 两个无符号数相乘，取高 32 位
prepare("076 MULHU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220b1b3;
execute(5);
check_reg(3,32'h7fffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 77，MULHU 两个无符号数相乘，取高 32 位
prepare("077 MULHU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0220b1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 78，MULHU 两个无符号数相乘，取高 32 位
prepare("078 MULHU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220b1b3;
execute(5);
check_reg(3,32'hfffffffe);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 79，DIV 有符号除法
// 这里用 -7 和 3 检查有符号除法，预期商为 -2。
prepare("079 DIV");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h0220c1b3;
execute(5);
check_reg(3,32'hfffffffe);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 80，DIV 有符号除法
prepare("080 DIV");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h0220c1b3;
execute(5);
check_reg(3,32'hfffffffe);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 81，DIV 有符号除法
prepare("081 DIV");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220c1b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 82，DIV 有符号除法
prepare("082 DIV");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0220c1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 83，DIV 有符号除法
prepare("083 DIV");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220c1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 84，DIVU 无符号除法
prepare("084 DIVU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h0220d1b3;
execute(5);
check_reg(3,32'h55555553);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 85，DIVU 无符号除法
prepare("085 DIVU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h0220d1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 86，DIVU 无符号除法
prepare("086 DIVU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220d1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 87，DIVU 无符号除法
prepare("087 DIVU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0220d1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 88，DIVU 无符号除法
prepare("088 DIVU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220d1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 89，REM 有符号取余
prepare("089 REM");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h0220e1b3;
execute(5);
check_reg(3,32'hffffffff);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 90，REM 有符号取余
prepare("090 REM");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h0220e1b3;
execute(5);
check_reg(3,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 91，REM 有符号取余
prepare("091 REM");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220e1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 92，REM 有符号取余
prepare("092 REM");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0220e1b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 93，REM 有符号取余
prepare("093 REM");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220e1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 94，REMU 无符号取余
prepare("094 REMU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hff908093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00310113;
dut.imem.RAM[4]=32'h0220f1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 95，REMU 无符号取余
prepare("095 REMU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hffd10113;
dut.imem.RAM[4]=32'h0220f1b3;
execute(5);
check_reg(3,32'h00000007);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 96，REMU 无符号取余
prepare("096 REMU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220f1b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 97，REMU 无符号取余
prepare("097 REMU");
dut.imem.RAM[0]=32'h800000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h0220f1b3;
execute(5);
check_reg(3,32'h80000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 98，REMU 无符号取余
prepare("098 REMU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h0220f1b3;
execute(5);
check_reg(3,32'h00000000);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 99，LB 读取一个字节并进行符号扩展
prepare("099 LB");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00000183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h00000001);
check_reg(4,32'h00000002);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 100，LB 读取一个字节并进行符号扩展
prepare("100 LB");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00100183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h0000007f);
check_reg(4,32'h00000080);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 101，LB 读取一个字节并进行符号扩展
prepare("101 LB");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00200183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'hffffffff);
check_reg(4,32'h00000000);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 102，LB 读取一个字节并进行符号扩展
prepare("102 LB");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00300183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'hffffff80);
check_reg(4,32'hffffff81);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 103，LBU 读取一个字节并在高位补零
prepare("103 LBU");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00004183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h00000001);
check_reg(4,32'h00000002);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 104，LBU 读取一个字节并在高位补零
prepare("104 LBU");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00104183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h0000007f);
check_reg(4,32'h00000080);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 105，LBU 读取一个字节并在高位补零
prepare("105 LBU");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00204183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h000000ff);
check_reg(4,32'h00000100);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 106，LBU 读取一个字节并在高位补零
prepare("106 LBU");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00304183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h00000080);
check_reg(4,32'h00000081);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 107，LH 读取 16 位并进行符号扩展
prepare("107 LH");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00001183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h00007f01);
check_reg(4,32'h00007f02);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 108，LH 读取 16 位并进行符号扩展
prepare("108 LH");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00201183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'hffff80ff);
check_reg(4,32'hffff8100);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 109，LHU 读取 16 位并在高位补零
prepare("109 LHU");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00005183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h00007f01);
check_reg(4,32'h00007f02);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 110，LHU 读取 16 位并在高位补零
prepare("110 LHU");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00205183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h000080ff);
check_reg(4,32'h00008100);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 111，LW 读取一个 32 位数
prepare("111 LW");
dut.imem.RAM[0]=32'h80ff80b7;
dut.imem.RAM[1]=32'hf0108093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00002183;
dut.imem.RAM[4]=32'h00118213;
execute(5);
check_reg(3,32'h80ff7f01);
check_reg(4,32'h80ff7f02);
check_mem(0,32'h80ff7f01);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 112，SB 写入一个字节
prepare("112 SB");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h00200023;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'hdeadbeab);
check_mem(0,32'hdeadbeab);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 113，SB 写入一个字节
prepare("113 SB");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h002000a3;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'hdeadabef);
check_mem(0,32'hdeadabef);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 114，SB 写入一个字节
prepare("114 SB");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h00200123;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'hdeabbeef);
check_mem(0,32'hdeabbeef);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 115，SB 写入一个字节
prepare("115 SB");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h002001a3;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'habadbeef);
check_mem(0,32'habadbeef);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 116，SH 写入两个字节
prepare("116 SH");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h00201023;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'hdead56ab);
check_mem(0,32'hdead56ab);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 117，SH 写入两个字节
prepare("117 SH");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h00201123;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'h56abbeef);
check_mem(0,32'h56abbeef);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 118，SW 写入四个字节
prepare("118 SW");
dut.imem.RAM[0]=32'hdeadc0b7;
dut.imem.RAM[1]=32'heef08093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h12345137;
dut.imem.RAM[4]=32'h6ab10113;
dut.imem.RAM[5]=32'h00202023;
dut.imem.RAM[6]=32'h00002183;
execute(7);
check_reg(3,32'h123456ab);
check_mem(0,32'h123456ab);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 119，BEQ 相等时跳转
prepare("119 BEQ");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h00208663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 120，BEQ 相等时跳转
prepare("120 BEQ");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00710113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h00208663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 121，BEQ 相等时跳转
prepare("121 BEQ");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h00208663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 122，BNE 不相等时跳转
prepare("122 BNE");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h00209663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 123，BNE 不相等时跳转
prepare("123 BNE");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00710113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h00209663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 124，BNE 不相等时跳转
prepare("124 BNE");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h00209663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 125，BLT 按有符号数比较，小于时跳转
prepare("125 BLT");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020c663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 126，BLT 按有符号数比较，小于时跳转
prepare("126 BLT");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00710113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020c663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 127，BLT 按有符号数比较，小于时跳转
prepare("127 BLT");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020c663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 128，BGE 按有符号数比较，大于等于时跳转
prepare("128 BGE");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020d663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 129，BGE 按有符号数比较，大于等于时跳转
prepare("129 BGE");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00710113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020d663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 130，BGE 按有符号数比较，大于等于时跳转
prepare("130 BGE");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020d663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 131，BLTU 按无符号数比较，小于时跳转
prepare("131 BLTU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020e663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 132，BLTU 按无符号数比较，小于时跳转
prepare("132 BLTU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00710113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020e663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 133，BLTU 按无符号数比较，小于时跳转
prepare("133 BLTU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020e663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 134，BGEU 按无符号数比较，大于等于时跳转
prepare("134 BGEU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00010113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020f663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 135，BGEU 按无符号数比较，大于等于时跳转
prepare("135 BGEU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00708093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'h00710113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020f663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000000);
check_reg(4,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 136，BGEU 按无符号数比较，大于等于时跳转
prepare("136 BGEU");
dut.imem.RAM[0]=32'h000000b7;
dut.imem.RAM[1]=32'h00008093;
dut.imem.RAM[2]=32'h00000137;
dut.imem.RAM[3]=32'hfff10113;
dut.imem.RAM[4]=32'h00000193;
dut.imem.RAM[5]=32'h0020f663;
dut.imem.RAM[6]=32'h00100193;
dut.imem.RAM[7]=32'h00302023;
dut.imem.RAM[8]=32'h00900213;
execute(9);
check_reg(3,32'h00000001);
check_reg(4,32'h00000009);
check_mem(0,32'h00000001);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 137，向低地址跳转的循环
prepare("137 BACKWARD_LOOP");
dut.imem.RAM[0]=32'h00300093;
dut.imem.RAM[1]=32'hfff08093;
dut.imem.RAM[2]=32'hfe009ee3;
dut.imem.RAM[3]=32'h00708113;
execute(4);
check_reg(1,32'h00000000);
check_reg(2,32'h00000007);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 138，跳转后清除错误路径上的指令
prepare("138 JAL_FLUSH");
dut.imem.RAM[0]=32'h00c002ef;
dut.imem.RAM[1]=32'h00002023;
dut.imem.RAM[2]=32'h06300293;
dut.imem.RAM[3]=32'h00128313;
execute(4);
check_reg(5,32'h00000004);
check_reg(6,32'h00000005);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 139，寄存器前递和跳转目标最低位清零
prepare("139 JALR_FORWARD_BIT0");
dut.imem.RAM[0]=32'h01100093;
dut.imem.RAM[1]=32'h000082e7;
dut.imem.RAM[2]=32'h00002023;
dut.imem.RAM[3]=32'h06300293;
dut.imem.RAM[4]=32'h00128313;
execute(5);
check_reg(5,32'h00000008);
check_reg(6,32'h00000009);
check_mem(0,32'ha5a5a5a5);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 140，读取地址后通过寄存器跳转
prepare("140 LOAD_JALR");
dut.imem.RAM[0]=32'h01800093;
dut.imem.RAM[1]=32'h00102023;
dut.imem.RAM[2]=32'h00002103;
dut.imem.RAM[3]=32'h000102e7;
dut.imem.RAM[4]=32'h00002223;
dut.imem.RAM[5]=32'h06300293;
dut.imem.RAM[6]=32'h00128313;
execute(7);
check_reg(5,32'h00000010);
check_reg(6,32'h00000011);
check_mem(1,32'ha5a5a5a5);
if(stalls!=1) begin errors=errors+1;$display("FAIL %s stalls=%0d expected=1",test_name,stalls);end
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 141，写回和译码在同一周期使用同一寄存器
prepare("141 WB_ID");
dut.imem.RAM[0]=32'h00700093;
dut.imem.RAM[1]=32'h00000013;
dut.imem.RAM[2]=32'h00000013;
dut.imem.RAM[3]=32'h00108113;
execute(4);
check_reg(2,32'h00000008);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 142，两级同时能前递时的选择顺序
prepare("142 FORWARD_PRIORITY");
dut.imem.RAM[0]=32'h00100093;
dut.imem.RAM[1]=32'h00208093;
dut.imem.RAM[2]=32'h00408113;
dut.imem.RAM[3]=32'h00202023;
execute(4);
check_reg(1,32'h00000003);
check_reg(2,32'h00000007);
check_mem(0,32'h00000007);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
// 用例 143，零号寄存器的读取结果
prepare("143 X0");
dut.imem.RAM[0]=32'h07b00013;
dut.imem.RAM[1]=32'h00700093;
dut.imem.RAM[2]=32'h00102023;
dut.imem.RAM[3]=32'h00002003;
dut.imem.RAM[4]=32'h00900113;
execute(5);
check_reg(1,32'h00000007);
check_reg(2,32'h00000009);
cases_run=cases_run+1;if(errors==before_errors)$display("PASS %s",test_name);
$display("SUMMARY cases=%0d checks=%0d errors=%0d",cases_run,checks,errors);if(errors==0)$display("ALL TESTS PASSED");else $display("REGRESSION FAILED");$finish;end
initial begin #1000000;$display("FAIL global timeout");$finish;end
endmodule
