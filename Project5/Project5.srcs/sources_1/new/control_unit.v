`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 control_unit
// 版本 0.01，创建文件。

module control_unit(
input [6:0]op,input [2:0]func3,input [6:0]func7,output reg regwrite,
output reg [1:0]resultsrc,
output reg memwrite,
jump,
branch,
output reg[4:0] ALUcontrol,
output reg[2:0]branch_src,
output reg ALUsrc,
output reg [2:0]immsrc,
output reg [2:0]rdsrc,
output reg [1:0]sdsrc,
output reg jalr,lui
    );
    always@(*)
    begin
        regwrite=0;//是否写寄存器
        resultsrc=2'b00;// 选择写回寄存器的数据来源。
        memwrite=0;// 写入数据内存。
        jump=0;// JAL 或 JALR 执行无条件跳转。
        branch=0;// 执行条件分支。
        ALUcontrol=5'b00000;//ALU选择哪种计算
        branch_src=3'b000;//分支指令类型
        ALUsrc=0;//选择操作数B
        immsrc=3'b000;//立即数扩展方式
        rdsrc=3'b000;//数据内存读取方式
        sdsrc=2'b00;//数据内存存储方式
        jalr=0;//jalr指令为1
        lui=0;//lui指令为1
        case(op)
            // 例如 ADD x3, x1, x2 的机器码是 0x002081B3。它选中加法，并允许把结果写入寄存器。
            7'b0110011:// R 型寄存器运算。
            begin
                regwrite=1;
                if(func7[0]==0)
                case(func3)
                    3'b000:if(func7[5]==0)// ADD 两个寄存器相加
                                ALUcontrol=5'b00000;      
                            else if(func7[5]==1)// SUB 两个寄存器相减
                                    ALUcontrol=5'b00001;
                    3'b001:// SLL 逻辑左移
                        ALUcontrol=5'b00101;
                    3'b010:// SLT 按有符号数比较，小于时写入 1
                        ALUcontrol=5'b01000;
                    3'b011:// SLTU 按无符号数比较，小于时写入 1
                        ALUcontrol=5'b01001;
                    3'b100:// XOR 按位异或
                        ALUcontrol=5'b00100;
                    3'b101:if(func7[5]==0)// SRL 逻辑右移，左侧补零
                        ALUcontrol=5'b00110;
                                else ALUcontrol=5'b00111;// SRA 算术右移，左侧补符号位
                    3'b110:// OR 按位或
                        ALUcontrol=5'b00011;
                    3'b111:// AND 按位与
                        ALUcontrol=5'b00010;
                endcase
                else case(func3)// M 扩展的运算编码。
                    3'b000:ALUcontrol=5'b01010;// MUL 取乘积低 32 位
                    3'b001:ALUcontrol=5'b01011;// MULH 两个有符号数相乘，取高 32 位
                    3'b010:ALUcontrol=5'b01100;// MULHSU 有符号数乘无符号数，取高 32 位
                    3'b011:ALUcontrol=5'b01101;// MULHU 两个无符号数相乘，取高 32 位
                    3'b100:ALUcontrol=5'b01110;// DIV 有符号除法
                    3'b101:ALUcontrol=5'b01111;// DIVU 无符号除法
                    3'b110:ALUcontrol=5'b10000;// REM 有符号取余
                    3'b111:ALUcontrol=5'b10001;// REMU 无符号取余
                    default:ALUcontrol=5'b00000;
                endcase
            end
            7'b0010011:// I 型立即数运算。
            begin
                regwrite=1;
                ALUsrc=1;//选择扩展后立即数作为操作数B
                case(func3)
                    3'b000:// ADDI 寄存器加立即数
                        ALUcontrol=5'b00000; 
                    3'b001:// SLLI 按立即数指定的位数左移
                        ALUcontrol=5'b00101;
                    3'b010:// SLTI 按有符号数与立即数比较
                        ALUcontrol=5'b01000;
                    3'b011:// SLTIU 将扩展后的立即数按无符号数比较
                        ALUcontrol=5'b01001;
                    3'b100:// XORI 与立即数按位异或
                        ALUcontrol=5'b00100;
                    3'b101:if(func7[5]==0)// SRLI 按立即数指定的位数逻辑右移
                        ALUcontrol=5'b00110;
                         else ALUcontrol=5'b00111;// SRAI 按立即数指定的位数算术右移
                    3'b110:// ORI 与立即数按位相或
                        ALUcontrol=5'b00011;
                    3'b111:// ANDI 与立即数按位相与
                        ALUcontrol=5'b00010;
                endcase
            end
            // 例如 LW x3, 4(x1) 先计算地址 x1+4，再把该地址的内存数据写入 x3。
            7'b0000011:// I 型读取内存指令。
            begin
                regwrite=1;
                resultsrc=2'b01;
                ALUsrc=1;
                case(func3)
                    3'b000:rdsrc=3'b010;// LB 读取一个字节并进行符号扩展
                    3'b001:rdsrc=3'b001;// LH 读取 16 位并进行符号扩展
                    3'b010:rdsrc=3'b000;// LW 读取一个 32 位数
                    3'b100:rdsrc=3'b100;// LBU 读取一个字节并在高位补零
                    3'b101:rdsrc=3'b011;// LHU 读取 16 位并在高位补零
                endcase
            end
            // 例如 SW x2, 4(x1) 把 x2 的内容写入地址 x1+4。
            7'b0100011:// S 型写入内存指令。
            begin
                memwrite=1;
                ALUsrc=1;
                immsrc=3'b001;
                case(func3)
                    3'b000:sdsrc=2'b00;// SB 写入一个字节
                    3'b001:sdsrc=2'b01;// SH 写入两个字节
                    3'b010:sdsrc=2'b10;// SW 写入四个字节
                endcase
            end
            7'b1100011:// B 型条件分支。
                begin
                    branch=1;
                    immsrc=3'b010;
                    branch_src=func3;
                    case(func3)
                        3'b000:ALUcontrol=5'b00001;
                        3'b001:ALUcontrol=5'b00001;
                        3'b100:ALUcontrol=5'b01000;
                        3'b101:ALUcontrol=5'b01000;
                        3'b110:ALUcontrol=5'b01001;
                        3'b111:ALUcontrol=5'b01001;
                    endcase
                end
            7'b1100111:// JALR 按寄存器加偏移跳转，并保存返回地址
                begin
                    regwrite=1;
                    resultsrc=2'b10;
                    ALUsrc=1;
                    immsrc=3'b000;
                    jump=1;
                    jalr=1;
                end
            7'b1101111:// JAL 按指令地址加偏移跳转，并保存返回地址
                begin
                    regwrite=1;
                    resultsrc=2'b10;
                    immsrc=3'b100;
                    jump=1;
                end
            // LUI 直接使用高位立即数，AUIPC 还会加上这条指令自身的地址。
            7'b0110111:// LUI 将立即数放入结果的高 20 位。
                begin
                    regwrite=1;
                    immsrc=3'b011;
                    lui=1;
                    resultsrc=2'b11;
                end
            7'b0010111:// AUIPC 将高位立即数加到当前指令地址。
                begin
                    regwrite=1;
                    immsrc=3'b011;
                    resultsrc=2'b11;
                end
            7'b1010011: 
                begin // OP-FP（Zfinx：复用 x0~x31）
                    regwrite = 1'b1;
                    case (func7)
                        7'b0000000: ALUcontrol = 5'b10010; // FADD.S
                        7'b0000100: ALUcontrol = 5'b10011; // FSUB.S
                        7'b0001000: ALUcontrol = 5'b10100; // FMUL.S
                        7'b0001100: ALUcontrol = 5'b10101; // FDIV.S
                        default: regwrite = 1'b0;
                    endcase
                end
        endcase
    end
endmodule
