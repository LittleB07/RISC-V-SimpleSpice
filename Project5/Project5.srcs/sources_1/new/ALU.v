`timescale 1ns / 1ps
// 创建时间 2026/10/28 10:04:57
// 模块名称 ALU
// 版本 0.01，创建文件。

// A、B 是两个操作数，ALUcontrol 选择运算。result 送到下一级，branch_en 告诉流水线分支条件是否成立。
module ALU(input clk,reset,output waitE,
input [4:0]ALUcontrol,input [31:0]A,B,input [2:0]branch_src,output reg[31:0]result,output reg branch_en,input [31:0]branch_B
    );
    wire mulwaitE,divwaitE,fpwaitE;
    wire signed [63:0]signed_A,signed_B,unsigned_A,unsigned_B;
    wire [31:0]div_A,div_B,result_divide,remainder;
    wire sign_divide_en,divide_en,start,busy,done;
    reg divide_sign,remainder_sign;
    assign signed_A={{32{A[31]}},A};
    assign signed_B={{32{B[31]}},B};
    assign unsigned_A={32'b0,A};
    assign unsigned_B={32'b0,B};
    assign start = divide_en && !busy && !done;

    // ================= 浮点运算单元（FADD/FSUB/FMUL/FDIV） =================
    wire fp_add_en = (ALUcontrol == 5'b10010) || (ALUcontrol == 5'b10011);
    wire fp_mul_en = (ALUcontrol == 5'b10100);
    wire fp_div_en = (ALUcontrol == 5'b10101);
    wire fp_en     = fp_add_en || fp_mul_en || fp_div_en;

    wire fp_add_busy, fp_add_done;
    wire fp_mul_busy, fp_mul_done;
    wire fp_div_busy, fp_div_done;
    wire [31:0] fp_add_out, fp_mul_out, fp_div_out;

    wire fp_add_start = fp_add_en && !fp_add_busy && !fp_add_done;
    wire fp_mul_start = fp_mul_en && !fp_mul_busy && !fp_mul_done;
    wire fp_div_start = fp_div_en && !fp_div_busy && !fp_div_done;

    wire fp_done = (fp_add_en && fp_add_done)
                || (fp_mul_en && fp_mul_done)
                || (fp_div_en && fp_div_done);
    assign fpwaitE = fp_en && !fp_done;

    fp_addsub u_fp_addsub(
        .clk    (clk),
        .reset  (reset),
        .start  (fp_add_start),
        .busy   (fp_add_busy),
        .done   (fp_add_done),
        .a      (A),
        .b      (branch_B),
        .is_sub (ALUcontrol == 5'b10011),
        .out    (fp_add_out)
    );

    fp_mul u_fp_mul(
        .clk   (clk),
        .reset (reset),
        .start (fp_mul_start),
        .busy  (fp_mul_busy),
        .done  (fp_mul_done),
        .a     (A),
        .b     (branch_B),
        .out   (fp_mul_out)
    );

    fp_div u_fp_div(
        .clk   (clk),
        .reset (reset),
        .start (fp_div_start),
        .busy  (fp_div_busy),
        .done  (fp_div_done),
        .a     (A),
        .b     (branch_B),
        .out   (fp_div_out)
    );
    // ======================================================================


    // =============================乘法运算单元==============================
    wire a_signed = (ALUcontrol == 5'b01011) ||   // MULH 把第一个操作数当作有符号数。
                    (ALUcontrol == 5'b01100);     // MULHSU 也把第一个操作数当作有符号数。
    wire b_signed = (ALUcontrol == 5'b01011);     // 三条取高位的乘法中，只有 MULH 把第二个操作数当作有符号数。
    // 两个操作数各分成高、低两半，第一周期保存四个部分积，第二周期组合出结果。
    wire signed [16:0] a_lo = {1'b0, A[15:0]};
    wire signed [16:0] b_lo = {1'b0, B[15:0]};
    wire signed [16:0] a_hi = {a_signed && A[31], A[31:16]};
    wire signed [16:0] b_hi = {b_signed && B[31], B[31:16]};

    reg signed [33:0] p_ll, p_hl, p_lh, p_hh;
    wire is_mul;//判断是否是乘法指令
    assign is_mul=(ALUcontrol==5'b01010)||(ALUcontrol==5'b01011)||(ALUcontrol==5'b01100)||(ALUcontrol==5'b01101);
    reg  mul_ready;//
    wire mul_start = is_mul && !mul_ready;//乘法计算第一拍为1
    assign mulwaitE  = mul_start;//乘法计算第一拍，暂停后续指令
    wire [65:0]mulresult;
    always @(posedge clk) begin
        if (reset)
        mul_ready <= 1'b0;
        else
        mul_ready <= mul_start;
    end
    //reset时，mul_ready=0,mul_start=0
    //is_mul=1时，mul_start=1,mul_ready=0，此时暂停
    //下一拍，mul_ready=1,此时mul_start=0，继续
    //再下一拍，mul_ready=0,mul_start=0,等待下一个
    always @(posedge clk) begin
        if (mul_start) begin
            p_ll <= a_lo * b_lo;
            p_hl <= a_hi * b_lo;
            p_lh <= a_lo * b_hi;
            p_hh <= a_hi * b_hi;
        end
    end
// 低半乘低半直接相加，两个交叉项左移 16 位，高半乘高半左移 32 位。
    assign mulresult = {30'b0, p_ll}
                 + ({{30{p_hl[33]}}, p_hl} << 16)
                 + ({{30{p_lh[33]}}, p_lh} << 16)
                 + ({{30{p_hh[33]}}, p_hh} << 32);
    //======================================================================

    // =============================除法运算单元=============================
    // int除法器的实现
    assign divwaitE=divide_en&&(!done);
    assign sign_divide_en=(ALUcontrol==5'b01110)||(ALUcontrol==5'b10000);
    assign divide_en=sign_divide_en||(ALUcontrol==5'b01111)||(ALUcontrol==5'b10001);
    assign div_A=(sign_divide_en&&A[31])?-A:A;
    assign div_B=(sign_divide_en&&B[31])?-B:B;
    divider d(clk,reset,start,busy,done,div_A,div_B,result_divide,remainder);
    //处理除法的符号问题
    always@(posedge clk)//使用原始AB在除法器锁存操作数时取符号
        if(reset)begin
            divide_sign<=0;
            remainder_sign<=0;
        end else if(start)begin
            divide_sign<=sign_divide_en&&(A[31]^B[31])&&(B!=0);
            remainder_sign<=sign_divide_en&&A[31];
        end
    //======================================================================

    assign waitE = mulwaitE || divwaitE || fpwaitE;// 只要有一个运算单元忙，就暂停流水线。
//处理ALU运算
    always@(*)
    begin   
        case(ALUcontrol)
            5'b00000:result=A+B;// ADD 两个寄存器相加
            5'b00001:result=A-B;// SUB 两个寄存器相减
            5'b00010:result=A&B;// AND 按位与
            5'b00011:result=A|B;// OR 按位或
            5'b00100:result=A^B;// XOR 按位异或
            // 例如把 0x80000000 右移一位，逻辑右移得到 0x40000000，算术右移得到 0xC0000000。
            5'b00101:result=A<<B[4:0];//sll逻辑左移
            5'b00110:result=A>>B[4:0];//srl逻辑右移
            5'b00111:result=$signed(A)>>>B[4:0];//sra算术右移
            5'b01000:result=($signed(A)<$signed(B));// SLT 按有符号数比较，小于时输出 1。
            5'b01001:result=A<B;// SLTU 按无符号数比较，小于时输出 1。
            5'b01010:result=mulresult[31:0];//mul乘法低位
            5'b01011:result=mulresult[63:32];//mulh有符号数乘法高位
            5'b01100:result=mulresult[63:32];//mulhsu有符号数与无符号数乘法高位
            5'b01101:result=mulresult[63:32];//mulhu无符号数乘法高位
            5'b01110:result=divide_sign?-result_divide:result_divide;//div有符号数除法，规定如果除数为0，结果为-1
            5'b01111:result=result_divide;//divu无符号数除法
            5'b10000:result=remainder_sign?-remainder:remainder;//rem有符号数取余，如果B=0则结果为A
            5'b10001:result=remainder;//remu无符号数取余
            5'b10010: result = fp_add_out;//浮点加法                                 
            5'b10011: result = fp_add_out;//浮点减法                                 
            5'b10100: result = fp_mul_out;//浮点乘法                                 
            5'b10101: result = fp_div_out;//浮点除法
            default:result=32'b0;
        endcase
    end

//处理分支指令判断
    always @* begin
    case (branch_src)
        3'b000: branch_en=(A == branch_B);                  // BEQ 相等时跳转
        3'b001: branch_en=(A != branch_B);                  // BNE 不相等时跳转
        3'b100: branch_en=($signed(A) < $signed(branch_B)); // BLT 按有符号数比较，小于时跳转
        3'b101: branch_en=($signed(A) >= $signed(branch_B));// BGE 按有符号数比较，大于等于时跳转
        3'b110: branch_en=(A < branch_B);                   // BLTU 按无符号数比较，小于时跳转
        3'b111: branch_en=(A >= branch_B);                  // BGEU 按无符号数比较，大于等于时跳转
        default: branch_en= 1'b0;
    endcase
    end
endmodule
