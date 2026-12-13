`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 datapath
// 版本 0.01，创建文件。

// F、D、E、M、W 分别是取指、译码、执行、访存、写回。信号名末尾的字母表示它属于哪一级。
module datapath(
input clk,reset,output [31:0]PCF,input [31:0]instr,output [31:0]readdata_addr,writedata,output write_en,input [31:0]readdata,output [1:0]sdsrcM
    );
    wire regwriteD,regwriteE,regwriteM,regwriteW,memwriteD,memwriteE,memwriteM,jumpD,jumpE,branchD,branchE;
    wire ALUsrcD,ALUsrcE,PCsrcE,branch_en,stallF,stallD,stallE,flushD,flushE,jalrD,jalrE,luiD,luiE,waitE;
    wire [1:0]resultsrcD,resultsrcE,resultsrcM,resultsrcW,forwardAE,forwardBE,sdsrcD,sdsrcE;
    wire [2:0]immsrcD,rdsrcD,rdsrcE,rdsrcM,branchcontrolD,branchcontrolE;
    wire [4:0]ALUcontrolD,ALUcontrolE,Rs1D,Rs2D,RdD,Rs1E,Rs2E,RdE,RdM,RdW;
    wire [31:0]ALUresultE_set0,instrD,PC_next,PCD,PCE,immD,immE,RD1,RD2,RD1E,RD2E,srcAE,srcBE,writedataE,writedataM,ALUresultE,ALUresultM,ALUresultW;
    wire[31:0] readdataM,readdataW,PCplus4F,PCplus4D,PCplus4E,PCplus4M,PCplus4W,resultW,PCtargetE,PCtargetE_after_predict,PCtargetM,PCtargetW,PC_next_j,forward_resultM;
    wire [31:0]pred_PCtargetF,pred_PCtargetD,pred_PCtargetE;//pred_PCtargetF是BTB预测是否跳转后的目标地址
    // 例如 ADD x3, x1, x2，这三个字段分别给出源寄存器编号 1、2 和目的寄存器编号 3。
    assign Rs1D=instrD[19:15];
    assign Rs2D=instrD[24:20];
    assign RdD=instrD[11:7];
    assign writedata=writedataM;
    assign write_en=memwriteM;
    assign readdata_addr=ALUresultM;
    
    assign PCtargetE=luiE?immE:(PCE+immE);
    // JALR 先计算寄存器加偏移，再把目标地址的最低位清零。
    assign ALUresultE_set0={ALUresultE[31:1],1'b0};
    assign forward_resultM=(resultsrcM == 2'b11)?PCtargetM:(resultsrcM==2'b10)?PCplus4M:ALUresultM;
    assign PCtargetE_after_predict=(jumpE||branch_en)?PCtargetE:PCplus4E;//真正应该跳转的地址
    //assign PCsrcE=jumpE||(branchE&&(pred_PCtargetE!=PCtargetE_after_predict));用下面语句替代，以进行时序优化
    wire wrong_if_takenE;
    wire wrong_if_not_takenE;
    assign wrong_if_takenE     = (pred_PCtargetE != PCtargetE);// 预测地址和实际跳转地址不同时置 1。
    assign wrong_if_not_takenE = (pred_PCtargetE != PCplus4E);// 预测地址和顺序执行地址不同时置 1。
    assign PCsrcE = jumpE ||(branchE && (branch_en ? wrong_if_takenE: wrong_if_not_takenE));//分支预测失败时冲刷

    // 取指级
    reg32_stall PC(clk,reset,stallF,0,PC_next,PCF);
    mux_2 PC_mux(pred_PCtargetF,PC_next_j,PCsrcE,PC_next);
    mux_2 jal_mux(PCtargetE_after_predict,ALUresultE_set0,jalrE,PC_next_j);
    BTB btb(clk,reset,branchE,branch_en,PCE,PCtargetE,PCplus4F,PCF,pred_PCtargetF);
    //pred_PCtargetF为经过分支预测判断后的下一个PC要取的地址
    assign PCplus4F=PCF+4;
    // 取指级到译码级的寄存器
    reg32_stall instrFD(clk,reset,stallD,flushD,instr,instrD);
    
    reg32_stall PCFD(clk,reset,stallD,1'b0,PCF,PCD);
    reg32_stall PCplus4FD(clk,reset,stallD,1'b0,PCplus4F,PCplus4D);
    reg32_stall pred_PCtargetFD(clk,reset,stallD,1'b0,pred_PCtargetF,pred_PCtargetD);
    // 译码级
    // regf 取出两个操作数，imm_extend 拼出立即数，control 决定后面几个阶段要做什么。
    reg_file regf(clk,regwriteW,instrD[19:15],instrD[24:20],RdW,resultW,RD1,RD2);
    extend imm_extend(immsrcD,instrD[31:7],immD);
    control_unit control(instrD[6:0],instrD[14:12],instrD[31:25],regwriteD,resultsrcD,memwriteD,jumpD,branchD,ALUcontrolD,branchcontrolD,ALUsrcD,immsrcD,rdsrcD,sdsrcD,jalrD,luiD);
    // 译码级到执行级的寄存器
    // 目的寄存器编号和写入信号跟着指令一起走，到写回级时还能知道应当写入哪个寄存器。
    reg1_stall regwriteDE(clk,reset,stallE,flushE,regwriteD,regwriteE);
    reg2_stall resultsrcDE(clk,reset,stallE,flushE,resultsrcD,resultsrcE);
    reg1_stall memwriteDE(clk,reset,stallE,flushE,memwriteD,memwriteE);
    reg3_stall rdsrcDE(clk,reset,stallE,flushE,rdsrcD,rdsrcE);
    reg2_stall sdsrcDE(clk,reset,stallE,flushE,sdsrcD,sdsrcE);
    reg1_stall jumpDE(clk,reset,stallE,flushE,jumpD,jumpE);
    reg1_stall jalrDE(clk,reset,stallE,flushE,jalrD,jalrE);
    reg1_stall branchDE(clk,reset,stallE,flushE,branchD,branchE);
    reg5_stall ALUcontrolDE(clk,reset,stallE,flushE,ALUcontrolD,ALUcontrolE);
    reg3_stall branchcontrolDE(clk,reset,stallE,flushE,branchcontrolD,branchcontrolE);
    reg1_stall ALUsrcDE(clk,reset,stallE,flushE,ALUsrcD,ALUsrcE);
    reg32_stall RD1DE(clk,reset,stallE,1'b0,RD1,RD1E);
    reg32_stall RD2DE(clk,reset,stallE,1'b0,RD2,RD2E);
    reg32_stall PCDE(clk,reset,stallE,1'b0,PCD,PCE);
    reg5_stall Rs1DE(clk,reset,stallE,flushE,Rs1D,Rs1E);
    reg5_stall Rs2DE(clk,reset,stallE,flushE,Rs2D,Rs2E);
    reg5_stall RdDE(clk,reset,stallE,flushE,RdD,RdE);
    reg32_stall immDE(clk,reset,stallE,flushE,immD,immE);
    reg32_stall PCplus4DE(clk,reset,stallE,flushE,PCplus4D,PCplus4E);
    reg1_stall luiDE(clk,reset,stallE,flushE,luiD,luiE);
    reg32_stall pred_PCtargetDE(clk,reset,stallE,flushE,pred_PCtargetD,pred_PCtargetE);
    
    //前递选择提前到 D 级计算
    // 预测下一拍进 E 级后，源操作数 Rs1 是否会命中 M 级（来自当前 E）或 W 级（来自当前 M）
    wire a_hit_m_D = regwriteE && (RdE != 5'd0) && (RdE == Rs1D);
    wire a_hit_w_D = regwriteM && (RdM != 5'd0) && (RdM == Rs1D);

    // 预测下一拍进 E 级后，源操作数 Rs2 是否会命中 M 级或 W 级
    wire b_hit_m_D = regwriteE && (RdE != 5'd0) && (RdE == Rs2D);
    wire b_hit_w_D = regwriteM && (RdM != 5'd0) && (RdM == Rs2D);

    // 编码成 2 位前递选择信号：
    //   2'b10：选择 M 级前递结果 forward_resultM
    //   2'b01：选择 W 级写回结果 resultW
    //   2'b00：无数据相关，直接使用从寄存器堆读出的 RD1E / RD2E
    wire [1:0] fwdAD = a_hit_m_D ? 2'b10 : (a_hit_w_D ? 2'b01 : 2'b00);
    wire [1:0] fwdBD = b_hit_m_D ? 2'b10 : (b_hit_w_D ? 2'b01 : 2'b00);

    // 将 D 级算好的前递选择打一拍送到 E 级；
    wire [1:0] fwdAE, fwdBE;
    reg2_stall fwdADE(clk, reset, stallE, flushE, fwdAD, fwdAE);
    reg2_stall fwdBDE(clk, reset, stallE, flushE, fwdBD, fwdBE);

    //mux_3 srcAE_mux(RD1E,resultW,forward_resultM,forwardAE,srcAE); 

    // 执行级
    // 直接用 D→E 寄存下来的 fwdAE / fwdBE 做三选一，
    // E 级不再做 5 位寄存器号比较，大幅缩短前递到分支判断和乘法器的组合延迟。
    assign srcAE      = (fwdAE == 2'b10) ? forward_resultM :
                        (fwdAE == 2'b01) ? resultW         : RD1E;
    assign writedataE = (fwdBE == 2'b10) ? forward_resultM :
                        (fwdBE == 2'b01) ? resultW         : RD2E;
    // 如果源寄存器刚被前面的指令更新，就直接取它的结果。M、W 同时匹配时，M 级的数据更新。
    //assign a_hit_m = regwriteM && (RdM != 5'd0) && (RdM == Rs1E);
    //assign a_hit_w = regwriteW && (RdW != 5'd0) && (RdW == Rs1E);
    //assign srcAE = ({32{a_hit_m}}& forward_resultM)| ({32{!a_hit_m && a_hit_w}} & resultW) | ({32{!a_hit_m && !a_hit_w}} & RD1E);
    //mux_3 srcBE_mux(RD2E,resultW,forward_resultM,forwardBE,writedataE);
    //wire b_hit_m, b_hit_w;
    //assign b_hit_m = regwriteM && (RdM != 5'd0) && (RdM == Rs2E);
    //assign b_hit_w = regwriteW && (RdW != 5'd0) && (RdW == Rs2E);
    //assign writedataE = ({32{b_hit_m}} & forward_resultM) | ({32{!b_hit_m && b_hit_w}} & resultW) | ({32{!b_hit_m && !b_hit_w}} & RD2E);
       
              
    // SW 用立即数计算地址，同时保留第二个寄存器里的值作为要写入内存的数据。
    assign srcBE=ALUsrcE?immE:writedataE;
    ALU alu(clk,reset,waitE,ALUcontrolE,srcAE,srcBE,branchcontrolE,ALUresultE,branch_en,writedataE);
    // 执行级到访存级的寄存器
    // 乘法尚未算完时，先关闭传给 M 级的写入信号，等结果准备好再向后传。
    reg1 regwriteEM(clk,reset,0,regwriteE&&(!waitE),regwriteM);
    reg2 resultsrcEM(clk,reset,0,resultsrcE,resultsrcM);
    reg1 memwriteEM(clk,reset,0,memwriteE&&(!waitE),memwriteM);
    reg3 rdsrcEM(clk,reset,0,rdsrcE,rdsrcM);
    reg2 sdsrcEM(clk,reset,0,sdsrcE,sdsrcM);
    reg32 ALUresultEM(clk,reset,0,ALUresultE,ALUresultM);
    reg32 writedataEM(clk,reset,0,writedataE,writedataM);
    reg5 RdEM(clk,reset,0,RdE,RdM);
    reg32 PCplus4EM(clk,reset,0,PCplus4E,PCplus4M);
    reg32 PCtargetEM(clk,reset,0,PCtargetE,PCtargetM);
    // 访存级
    readdata_control rdcon(rdsrcM,readdata,ALUresultM[1:0],readdataM);
    // 访存级到写回级的寄存器
    reg1 regwriteMW(clk,reset,0,regwriteM,regwriteW);
    reg2 resultsrcMW(clk,reset,0,resultsrcM,resultsrcW);
    reg32 ALUresultMW(clk,reset,0,ALUresultM,ALUresultW);
    reg32 readdataMW(clk,reset,0,readdataM,readdataW);
    reg5 RdMW(clk,reset,0,RdM,RdW);
    reg32 PCplus4MW(clk,reset,0,PCplus4M,PCplus4W);
    reg32 PCtargetMW(clk,reset,0,PCtargetM,PCtargetW);
    // 写回级
    // 跟踪 ADD x3, x1, x2 时，可以看 regwriteW、RdW 和 resultW。若两个操作数是 7 和 5，写回的就是 x3=12。
    mux4 resultmux(ALUresultW,readdataW,PCplus4W,PCtargetW,resultsrcW,resultW);
    //冲突处理单元
    hazard h(Rs1D,Rs2D,Rs1E,Rs2E,RdE,PCsrcE,waitE,resultsrcE,RdM,RdW,regwriteM,regwriteW,stallF,stallD,stallE,flushD,flushE,forwardAE,forwardBE);
endmodule
