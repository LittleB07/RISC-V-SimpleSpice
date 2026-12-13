`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 hazard
// 版本 0.01，创建文件。

// stall 让流水级保持原值，flush 清除进入下一级的指令或控制信号。
module hazard(
input [4:0]Rs1D,Rs2D,Rs1E,Rs2E,RdE,input PCsrcE,waitE,input[1:0]resultsrcE,input [4:0]RdM,RdW,input regwriteM,regwriteW,
output stallF,stallD,stallE,flushD,flushE,output reg[1:0]forwardAE,forwardBE
    );
    // 计算两个操作数的前递来源。
    always@(*)begin
            if(((Rs1E==RdM)&regwriteM)&(Rs1E!=0)) forwardAE=2'b10;
            // 源寄存器匹配 M 级的写回目标时，优先取 M 级的结果。
            else if(((Rs1E==RdW)&regwriteW)&(Rs1E!=0)) forwardAE=2'b01;
            //W阶段指令（需要写寄存器）的Rd与当前在E阶段的指令的Rs1相同，则使srcAE=resultW即准备写回寄存器的数据直接送到srcAE
            else forwardAE=2'b00;
            //Rs2E对应srcBE，规则同上
            if(((Rs2E==RdM)&regwriteM)&(Rs2E!=0)) forwardBE=2'b10;
            else if(((Rs2E==RdW)&regwriteW)&(Rs2E!=0)) forwardBE=2'b01;
            else forwardBE=2'b00;end
    // 检测读取内存之后紧跟使用结果的指令。
    wire loaduse;
    // 例如 LW x1, 0(x2) 后面紧跟 ADD x3, x1, x4。ADD 需要的 x1 尚未从内存读出，因此等待一个周期。
    assign loaduse=(resultsrcE==2'b01)&((Rs1D==RdE)|(Rs2D==RdE))&(RdE!=0);
    // 全部读取内存指令的 resultsrcE 都是 01。
    // 等待读取数据时暂停 F、D，等待运算单元时暂停 F、D、E。
    assign stallF=loaduse||waitE;
    assign stallD=loaduse||waitE;
    assign stallE=waitE;
    //如果E阶段指令需要跳转，则DE都刷新，如果lw触发停顿，则只需要E刷新
    assign flushD=PCsrcE;
    assign flushE=loaduse||PCsrcE;
endmodule
