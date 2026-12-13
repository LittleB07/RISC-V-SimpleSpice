`timescale 1ns / 1ps
// 创建时间 2026/11/04 09:51:44
// 模块名称 readdata_control
// 版本 0.01，创建文件。

module readdata_control(
input [2:0]rdsrc,input [31:0]data_in,input [1:0]shift,output reg[31:0]data_out
    );
    wire [31:0]data;
    // 先把选中的字节移到最低位。例如读到 0x80 时，LB 扩展为 0xFFFFFF80，LBU 扩展为 0x00000080。
    assign data=data_in>>{shift,3'b000};
    always@(*)
        case(rdsrc)
            3'b000:data_out=data;// LW 读取一个 32 位数
            3'b001:data_out={{16{data[15]}},data[15:0]};// LH 读取 16 位并进行符号扩展
            3'b010:data_out={{24{data[7]}},data[7:0]};// LB 读取一个字节并进行符号扩展
            3'b011:data_out={16'b0,data[15:0]};// LHU 读取 16 位并在高位补零
            3'b100:data_out={24'b0,data[7:0]};// LBU 读取一个字节并在高位补零
            default:data_out=32'b0;
        endcase
endmodule
