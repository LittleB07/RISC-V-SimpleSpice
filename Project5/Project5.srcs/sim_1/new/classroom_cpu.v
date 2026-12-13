`timescale 1ns/1ps
module classroom_cpu #(parameter GROUP=0) ();
    reg clk=0, reset=1, active=0;
    always #5 if (active) clk=~clk;
    top #(.BOARD_INPUT(0)) dut(.clk(clk),.reset(reset),.sw(9'b0),.seg(),.an(),.led());
    integer words, i, ticks, stops;
    reg [8*16-1:0] family;
    wire [31:0] pc_ex=dut.dp.PCE, pc_wb=dut.dp.PCplus4W-4;
    wire [31:0] operand_a=dut.dp.srcAE, operand_b=dut.dp.srcBE, result=dut.dp.resultW;
    wire [4:0] rd=dut.dp.RdW;
    wire write_reg=dut.dp.regwriteW, wait_ex=dut.dp.waitE;
    wire is_branch=dut.dp.branchE, taken=dut.dp.branch_en;
    wire [31:0] target=dut.dp.PC_next_j;
    wire load=dut.dp.regwriteM && dut.dp.resultsrcM==2'b01, store=dut.ram_write_en;
    wire [31:0] address=dut.data_addr, store_data=dut.writedata;
    wire [3:0] lanes=dut.dmem.byte_en;
    wire fp_start=dut.dp.alu.fp_add_start || dut.dp.alu.fp_mul_start || dut.dp.alu.fp_div_start;
    wire fp_done=dut.dp.alu.fp_done;
    // Simulation observers. F and D are the real DUT instruction buses.
    // The DUT carries decoded control after D. Preserve the sampled word for Wave.
    wire [31:0] insnF=dut.dp.instr, insnD=dut.dp.instrD;
    reg [31:0] insnE=0, insnM=0, insnW=0;
    always @(posedge clk) begin
        if(reset || dut.dp.flushE) insnE <= 0;
        else if(!dut.dp.stallE) insnE <= insnD;
        insnM <= (reset || wait_ex) ? 0 : insnE;
        insnW <= reset ? 0 : insnM;
    end
    wire [31:0] aE=operand_a, bE=operand_b, cmpBE=dut.dp.writedataE;
    wire [31:0] aluE=dut.dp.ALUresultE, immE=dut.dp.immE, upperE=dut.dp.PCtargetE;
    wire [4:0] shiftE=bE[4:0];
    wire [1:0] fwdAE=dut.dp.fwdAE, fwdBE=dut.dp.fwdBE;
    wire stallD=dut.dp.stallD, stallF=dut.dp.stallF, stallE=dut.dp.stallE;
    wire flushE=dut.dp.flushE, flushD=dut.dp.flushD, loadUse=dut.dp.h.loaduse;
    wire [31:0] pcF=dut.dp.PCF;
    // Hold the most recent nonzero-register write for long, iterative divides.
    reg [31:0] wbValue=0;
    reg [4:0] wbReg=0;
    always @(posedge clk)
        if (reset) begin wbReg<=0; wbValue<=0; end
        else if (write_reg && rd!=0) begin wbReg<=rd; wbValue<=result; end
    wire [31:0] loadDataM=dut.dp.readdataM, storeDataM=store_data;
    wire [31:0] mulHi=dut.dp.alu.mulresult[63:32], mulLo=dut.dp.alu.mulresult[31:0];
    wire [31:0] divQ=dut.dp.alu.result_divide, divRem=dut.dp.alu.remainder;
    wire [7:0] expDiff=dut.dp.alu.u_fp_addsub.exp_diff;
    wire roundUp=dut.dp.alu.u_fp_addsub.u_round.round_up;
    wire [47:0] mantProd=dut.dp.alu.u_fp_mul.p;
    wire [23:0] fpRem=dut.dp.alu.u_fp_div.rem;
    wire [31:0] addOut=dut.dp.alu.fp_add_out, mulOut=dut.dp.alu.fp_mul_out, divOut=dut.dp.alu.fp_div_out;
    // Each alias below is driven directly by an actual DUT register or RAM word.
    wire [31:0] memory_word=dut.dmem.RAM[64];
    wire [31:0] x0=dut.dp.regf.RAM[0];
    wire [31:0] x1=dut.dp.regf.RAM[1];
    wire [31:0] x2=dut.dp.regf.RAM[2];
    wire [31:0] x3=dut.dp.regf.RAM[3];
    wire [31:0] x4=dut.dp.regf.RAM[4];
    wire [31:0] x5=dut.dp.regf.RAM[5];
    wire [31:0] x6=dut.dp.regf.RAM[6];
    wire [31:0] x7=dut.dp.regf.RAM[7];
    wire [31:0] x8=dut.dp.regf.RAM[8];
    wire [31:0] x9=dut.dp.regf.RAM[9];
    wire [31:0] x10=dut.dp.regf.RAM[10];
    wire [31:0] x11=dut.dp.regf.RAM[11];
    wire [31:0] x12=dut.dp.regf.RAM[12];
    wire [31:0] x13=dut.dp.regf.RAM[13];
    wire [31:0] x14=dut.dp.regf.RAM[14];
    wire [31:0] x15=dut.dp.regf.RAM[15];
    wire [31:0] x16=dut.dp.regf.RAM[16];
    wire [31:0] x17=dut.dp.regf.RAM[17];
    wire [31:0] x18=dut.dp.regf.RAM[18];
    wire [31:0] x19=dut.dp.regf.RAM[19];
    wire [31:0] x20=dut.dp.regf.RAM[20];
    wire [31:0] x21=dut.dp.regf.RAM[21];
    wire [31:0] x22=dut.dp.regf.RAM[22];
    wire [31:0] x23=dut.dp.regf.RAM[23];
    wire [31:0] x24=dut.dp.regf.RAM[24];
    wire [31:0] x25=dut.dp.regf.RAM[25];
    wire [31:0] x26=dut.dp.regf.RAM[26];
    wire [31:0] x27=dut.dp.regf.RAM[27];
    wire [31:0] x28=dut.dp.regf.RAM[28];
    wire [31:0] x29=dut.dp.regf.RAM[29];
    wire [31:0] x30=dut.dp.regf.RAM[30];
    wire [31:0] x31=dut.dp.regf.RAM[31];
    reg [63:0] golden[0:2047];
    reg [63:0] current_write;
    integer seen;
    localparam BASE = 128*GROUP;
    initial $readmemh("class_expected.mem",golden);
    task prepare;
        input [8*16-1:0] name;
        begin
            family=name; active=1; reset=1; words=0;
            repeat(2) @(negedge clk);
            for(i=0;i<64;i=i+1) dut.imem.RAM[i]=32'h00000013;
            for(i=0;i<32;i=i+1) dut.dp.regf.RAM[i]=0;
            dut.dmem.RAM[63]=32'h12345678; dut.dmem.RAM[64]=32'h80ff7f01; dut.dmem.RAM[65]=32'h87654321;
            $display("BEGIN %0s t=%0d",name,$time);
        end
    endtask
    task set_x;
        input [4:0] r; input [31:0] value;
        begin dut.dp.regf.RAM[r]=value; $display("INPUT r=%0d val=%08h",r,value); end
    endtask
    task emit;
        input [31:0] ins;
        begin dut.imem.RAM[words]=ins; $display("ROM pc=%0d ins=%08h",4*words,ins); words=words+1; end
    endtask
    task ADD; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd0,d,7'h33}); end endtask
    task SUB; input [4:0] d,a,b; begin emit({7'd32,b,a,3'd0,d,7'h33}); end endtask
    task SLL; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd1,d,7'h33}); end endtask
    task SLT; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd2,d,7'h33}); end endtask
    task SLTU; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd3,d,7'h33}); end endtask
    task XOR; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd4,d,7'h33}); end endtask
    task SRL; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd5,d,7'h33}); end endtask
    task SRA; input [4:0] d,a,b; begin emit({7'd32,b,a,3'd5,d,7'h33}); end endtask
    task OR; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd6,d,7'h33}); end endtask
    task AND; input [4:0] d,a,b; begin emit({7'd0,b,a,3'd7,d,7'h33}); end endtask
    task MUL; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd0,d,7'h33}); end endtask
    task MULH; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd1,d,7'h33}); end endtask
    task MULHSU; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd2,d,7'h33}); end endtask
    task MULHU; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd3,d,7'h33}); end endtask
    task DIV; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd4,d,7'h33}); end endtask
    task DIVU; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd5,d,7'h33}); end endtask
    task REM; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd6,d,7'h33}); end endtask
    task REMU; input [4:0] d,a,b; begin emit({7'd1,b,a,3'd7,d,7'h33}); end endtask
    task ADDI; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd0,d,7'h13}); end endtask
    task SLTI; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd2,d,7'h13}); end endtask
    task SLTIU; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd3,d,7'h13}); end endtask
    task XORI; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd4,d,7'h13}); end endtask
    task ORI; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd6,d,7'h13}); end endtask
    task ANDI; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd7,d,7'h13}); end endtask
    task SLLI; input [4:0] d,a; input [11:0] imm; begin emit({7'd0,imm[4:0],a,3'd1,d,7'h13}); end endtask
    task SRLI; input [4:0] d,a; input [11:0] imm; begin emit({7'd0,imm[4:0],a,3'd5,d,7'h13}); end endtask
    task SRAI; input [4:0] d,a; input [11:0] imm; begin emit({7'd32,imm[4:0],a,3'd5,d,7'h13}); end endtask
    task LB; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd0,d,7'h03}); end endtask
    task LH; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd1,d,7'h03}); end endtask
    task LW; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd2,d,7'h03}); end endtask
    task LBU; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd4,d,7'h03}); end endtask
    task LHU; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd5,d,7'h03}); end endtask
    task JALR; input [4:0] d,a; input [11:0] imm; begin emit({imm,a,3'd0,d,7'h67}); end endtask
    task SB; input [4:0] b,a; input [11:0] imm; begin emit({imm[11:5],b,a,3'd0,imm[4:0],7'h23}); end endtask
    task SH; input [4:0] b,a; input [11:0] imm; begin emit({imm[11:5],b,a,3'd1,imm[4:0],7'h23}); end endtask
    task SW; input [4:0] b,a; input [11:0] imm; begin emit({imm[11:5],b,a,3'd2,imm[4:0],7'h23}); end endtask
    task BEQ; input [4:0] a,b; input [12:0] off; begin emit({off[12],off[10:5],b,a,3'd0,off[4:1],off[11],7'h63}); end endtask
    task BNE; input [4:0] a,b; input [12:0] off; begin emit({off[12],off[10:5],b,a,3'd1,off[4:1],off[11],7'h63}); end endtask
    task BLT; input [4:0] a,b; input [12:0] off; begin emit({off[12],off[10:5],b,a,3'd4,off[4:1],off[11],7'h63}); end endtask
    task BGE; input [4:0] a,b; input [12:0] off; begin emit({off[12],off[10:5],b,a,3'd5,off[4:1],off[11],7'h63}); end endtask
    task BLTU; input [4:0] a,b; input [12:0] off; begin emit({off[12],off[10:5],b,a,3'd6,off[4:1],off[11],7'h63}); end endtask
    task BGEU; input [4:0] a,b; input [12:0] off; begin emit({off[12],off[10:5],b,a,3'd7,off[4:1],off[11],7'h63}); end endtask
    task FADD_S; input [4:0] d,a,b; input [2:0] rm; begin emit({7'd0,b,a,rm,d,7'h53}); end endtask
    task FSUB_S; input [4:0] d,a,b; input [2:0] rm; begin emit({7'd4,b,a,rm,d,7'h53}); end endtask
    task FMUL_S; input [4:0] d,a,b; input [2:0] rm; begin emit({7'd8,b,a,rm,d,7'h53}); end endtask
    task FDIV_S; input [4:0] d,a,b; input [2:0] rm; begin emit({7'd12,b,a,rm,d,7'h53}); end endtask
    task LUI; input [4:0] d; input [19:0] imm; begin emit({imm,d,7'h37}); end endtask
    task AUIPC; input [4:0] d; input [19:0] imm; begin emit({imm,d,7'h17}); end endtask
    task JAL; input [4:0] d; input [20:0] off; begin emit({off[20],off[10:1],off[11],off[19:12],d,7'h6f}); end endtask
    task execute_program;
        integer j;
        begin
            emit(32'h0000006f);
            if (^golden[BASE] === 1'bx) $fatal(1,"reference file missing");
            // Keep the first word stable for one full cycle before releasing reset.
            @(negedge clk);
            reset=0; stops=0; ticks=0; seen=0;
            while(stops<3 && ticks<1500) begin
                @(posedge clk);
                ticks=ticks+1;
                if((^{write_reg,load,store,wait_ex,pc_ex,fp_start,fp_done})===1'bx) $fatal(1,"unknown pipeline control");
                $display("PIPE t=%0d pc=%0d pcF=%0d d=%08h e=%08h m=%08h fwda=%0d fwdb=%0d a=%08h b=%08h holdF=%0d holdD=%0d holdE=%0d killD=%0d killE=%0d lu=%0d waitE=%0d",
                    $time,pc_ex,pcF,insnD,insnE,insnM,fwdAE,fwdBE,aE,bE,stallF,stallD,stallE,flushD,flushE,loadUse,wait_ex);
                if(dut.dp.PCF<(words-1)*4)
                    $display("FETCH t=%0d pc=%0d ins=%08h",$time,dut.dp.PCF,insnF);
                if(insnE!=0 && !wait_ex && pc_ex<(words-1)*4)
                    $display("EXEC t=%0d pc=%0d ins=%08h",$time,pc_ex,insnE);
                if(load || store) begin
                    if(insnM !== dut.imem.RAM[(dut.dp.PCplus4M-4)>>2]) $fatal(1,"M-stage instruction mismatch");
                end
                if(write_reg && rd!=0 && insnW !== dut.imem.RAM[pc_wb>>2]) $fatal(1,"W-stage instruction mismatch");
                if(write_reg && rd!=0) begin
                    seen=seen+1;
                    current_write={pc_wb[15:0],11'b0,rd,result};
                    if(seen>golden[BASE] || current_write !== golden[BASE+seen]) begin
                        $display("MISMATCH %0s write %0d expected=%h actual=%h",family,seen,golden[BASE+seen],current_write);
                        $fatal(1,"writeback mismatch");
                    end
                end
                if(write_reg && rd!=0) $display("WB t=%0d pc=%0d rd=%0d val=%08h",$time,pc_wb,rd,result);
                if(load || store) $display("MEM t=%0d pc=%0d wr=%0d addr=%08h lanes=%h val=%08h",$time,dut.dp.PCplus4M-4,store,address,lanes,store_data);
                if(is_branch) $display("BR t=%0d pc=%0d go=%0d next=%08h",$time,pc_ex,taken,dut.dp.PCtargetE_after_predict);
                if(dut.dp.jumpE && pc_ex!=(words-1)*4) $display("JUMP t=%0d pc=%0d next=%08h",$time,pc_ex,target);
                if(wait_ex) $display("WAIT t=%0d pc=%0d",$time,pc_ex);
                if(fp_start || fp_done) $display("FP t=%0d pc=%0d start=%0d done=%0d",$time,pc_ex,fp_start,fp_done);
                if(dut.dp.jumpE && pc_ex==(words-1)*4) stops=stops+1;
            end
            if(stops<3) $fatal(1,"program timeout");
            @(negedge clk);
            for(j=0;j<32;j=j+1) $display("REG r=%0d val=%08h",j,dut.dp.regf.RAM[j]);
            for(j=63;j<=65;j=j+1) $display("RAM idx=%0d val=%08h",j,dut.dmem.RAM[j]);
            if(seen!=golden[BASE]) $fatal(1,"missing writeback");
            for(j=0;j<32;j=j+1)
                if(dut.dp.regf.RAM[j]!==golden[BASE+64+j][31:0]) $fatal(1,"final register mismatch");
            for(j=0;j<3;j=j+1)
                if(dut.dmem.RAM[63+j]!==golden[BASE+96+j][31:0]) $fatal(1,"final RAM mismatch");
            $display("END %0s t=%0d",family,$time);
            active=0;
        end
    endtask
endmodule
