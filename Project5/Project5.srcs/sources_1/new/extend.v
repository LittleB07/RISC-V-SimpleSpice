`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 extend
// 版本 0.01，创建文件。

// 立即数是直接写在指令中的常数。这里按指令格式取出各个位段，拼成 32 位。
module extend(input [2:0]immtype,
input [31:7]data,output reg[31:0]imm
    );
    always@(*)
        case(immtype)
            // 例如 ADDI 的 12 位立即数 0xFFC 表示 -4。复制最高位后，32 位结果是 0xFFFFFFFC。
            3'b000:imm<={{21{data[31]}},data[30:20]};// I 型立即数，复制符号位。
            3'b001:imm<={{21{data[31]}},data[30:25],data[11:7]};// S 型偏移，分成两个位段存放。
            3'b010:imm<={{20{data[31]}},data[7],data[30:25],data[11:8],1'b0};// B 型分支偏移，最低位补零。
            3'b011:imm<={data[31:12],12'b0};// U 型高位立即数，低 12 位补零。
            3'b100:imm<={{12{data[31]}},data[19:12],data[20],data[30:21],1'b0};// J 型跳转偏移，最低位补零。
            default:imm<=31'b0;
        endcase
endmodule
