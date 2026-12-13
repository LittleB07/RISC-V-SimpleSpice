// The bridge only moves bytes and counts clocks. The CPU writes every result word.
module top_uart_spice #(parameter BIT_TICKS=868)(
    input clk, BTNC, RsRx, input [1:0] sw,
    output RsTx, output [3:0] led, an, output [6:0] seg
);
    (* ASYNC_REG="TRUE" *) reg btn_meta=1, freeze=1;
    always @(posedge clk) begin btn_meta<=BTNC; freeze<=btn_meta; end
    wire [7:0] rx_byte;
    wire rx_valid, framing_error, tx_ready;
    reg tx_valid;
    reg [7:0] tx_byte;
    uart_rx #(BIT_TICKS) rx(clk,freeze,RsRx,rx_byte,rx_valid,framing_error);
    uart_tx #(BIT_TICKS) tx(clk,freeze,tx_valid,tx_byte,tx_ready,RsTx);

    function [15:0] crc_byte;
        input [15:0] crc;
        input [7:0] b;
        integer k;
        reg [15:0] v;
        begin
            v=crc^{b,8'h00};
            for(k=0;k<8;k=k+1)
                v=v[15] ? (v<<1)^16'h1021 : v<<1;
            crc_byte=v;
        end
    endfunction

    localparam HEADER_A=0, HEADER_B=1, PAYLOAD=2, STORE=3, CRC_LO=4, CRC_HI=5,
               RUN=6, REPLY_A=7, REPLY_B=8, SEND_CYCLES=9, LOAD_WORD=10,
               SEND_WORD=11, SEND_CRC_LO=12, SEND_CRC_HI=13;
    reg [3:0] state=HEADER_A;
    reg cpu_reset=1, done=0, bad_frame=0, displayed=0;
    reg [3:0] input_index;
    reg [4:0] output_index;
    reg [1:0] byte_index, status;
    reg [31:0] buffer_word, reply_word, elapsed_cycles;
    reg [31:0] av,ri,ro;
    reg [15:0] crc;
    reg [7:0] incoming_crc_lo;
    reg [18:0] idle_ticks=0;
    reg [22:0] activity=0;
    wire [31:0] pc,instr,cpu_addr,cpu_wdata,rdata;
    wire cpu_store;
    wire [1:0] cpu_size;
    // Input wire order is nonce, then the 13 ABI words. RAM places nonce last.
    wire [31:0] input_addr=input_index==0 ? 32'h134 : 32'hfc+{26'd0,input_index,2'b00};
    wire [31:0] bridge_addr=state==STORE ? input_addr : {23'd1,2'b00,output_index,2'b00};
    mem_inst imem(pc,instr);
    datapath dp(clk,cpu_reset,pc,instr,cpu_addr,cpu_wdata,cpu_store,rdata,cpu_size);
    mem_data dmem(.clk(clk),.write_en(cpu_reset ? state==STORE && !freeze : cpu_store),
                  .addr(cpu_reset ? bridge_addr : cpu_addr),
                  .writedata(cpu_reset ? buffer_word : cpu_wdata),
                  .sdsrc(cpu_reset ? 2'b10 : cpu_size),.readdata(rdata));
    wire finished=cpu_store && cpu_size==2 && cpu_addr==32'h14 && cpu_wdata==32'h600d;
    assign led={bad_frame, done && displayed && status==0, |activity,done};
    spice_display display(clk,done && displayed,sw,status,elapsed_cycles,av,ri,ro,seg,an);

    always @* begin
        tx_valid=1;
        case(state)
            REPLY_A: tx_byte=8'h55;
            REPLY_B: tx_byte=8'haa;
            SEND_CYCLES,SEND_WORD: tx_byte=reply_word[7:0];
            SEND_CRC_LO: tx_byte=crc[7:0];
            SEND_CRC_HI: tx_byte=crc[15:8];
            default: begin tx_valid=0; tx_byte=0; end
        endcase
    end

    always @(posedge clk) begin
        if (freeze) begin
            state<=HEADER_A; cpu_reset<=1; done<=0; displayed<=0; bad_frame<=0;
            activity<=0; idle_ticks<=0;
        end else begin
            if(rx_valid || (tx_ready && tx_valid)) activity<=23'd5000000;
            else if(activity!=0) activity<=activity-1'b1;
            if(rx_valid || state==HEADER_A || state>CRC_HI) idle_ticks<=0;
            else idle_ticks<=idle_ticks+1'b1;
            if ((state<=CRC_HI && framing_error) || idle_ticks==300000) begin
                state<=HEADER_A; bad_frame<=1; idle_ticks<=0;
            end else case(state)
                HEADER_A: if(rx_valid && rx_byte==8'haa) state<=HEADER_B;
                HEADER_B: if(rx_valid) begin
                    if(rx_byte==8'h55) begin
                        crc<=16'hffff; input_index<=0; byte_index<=0; state<=PAYLOAD;
                    end else if(rx_byte!=8'haa) state<=HEADER_A;
                end
                PAYLOAD: if(rx_valid) begin
                    buffer_word<={rx_byte,buffer_word[31:8]};
                    crc<=crc_byte(crc,rx_byte);
                    byte_index<=byte_index+1'b1;
                    if(byte_index==3) state<=STORE;
                end
                STORE: begin
                    input_index<=input_index+1'b1;
                    state<=input_index==13 ? CRC_LO : PAYLOAD;
                end
                CRC_LO: if(rx_valid) begin incoming_crc_lo<=rx_byte; state<=CRC_HI; end
                CRC_HI: if(rx_valid) begin
                    if({rx_byte,incoming_crc_lo}==crc) begin
                        bad_frame<=0; done<=0; displayed<=0; cpu_reset<=0;
                        elapsed_cycles<=0; state<=RUN;
                    end else begin bad_frame<=1; state<=HEADER_A; end
                end
                RUN: begin
                    elapsed_cycles<=elapsed_cycles+1'b1;
                    if(finished) begin cpu_reset<=1; done<=1; state<=REPLY_A; end
                    else if(elapsed_cycles==49999) begin cpu_reset<=1; state<=HEADER_A; end
                end
                REPLY_A: if(tx_ready) state<=REPLY_B;
                REPLY_B: if(tx_ready) begin
                    reply_word<=elapsed_cycles; byte_index<=0; output_index<=0;
                    crc<=16'hffff; state<=SEND_CYCLES;
                end
                LOAD_WORD: begin
                    reply_word<=rdata; state<=SEND_WORD;
                    case(output_index)
                        0: status<=rdata[1:0];
                        14: av<=rdata;
                        16: ri<=rdata;
                        17: begin ro<=rdata; displayed<=1; end
                    endcase
                end
                SEND_CYCLES,SEND_WORD: if(tx_ready) begin
                    crc<=crc_byte(crc,tx_byte);
                    reply_word<=reply_word>>8; byte_index<=byte_index+1'b1;
                    if(byte_index==3) begin
                        if(state==SEND_WORD) output_index<=output_index+1'b1;
                        state<=state==SEND_WORD && output_index==19 ? SEND_CRC_LO : LOAD_WORD;
                    end
                end
                SEND_CRC_LO: if(tx_ready) state<=SEND_CRC_HI;
                SEND_CRC_HI: if(tx_ready) state<=HEADER_A;
                default: begin state<=HEADER_A; cpu_reset<=1; end
            endcase
        end
    end
endmodule
