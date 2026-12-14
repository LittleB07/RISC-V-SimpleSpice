`timescale 1ns / 1ps
// UART bridge for SimpleSpice Plan B (LOAD_IMEM_AND_RUN).
// The bridge only moves bytes, loads IMEM while cpu_reset==1, clears DMEM output/done,
// and counts CPU cycles. The untouched 100 MHz CPU core computes every result word.
//
// Request frame (CMD = 0x02, LOAD_IMEM_AND_RUN):
//   [0..1]   0xAA, 0x55               (frame header)
//   [2]      0x02                     (command: LOAD_IMEM_AND_RUN)
//   [3..4]   word_count (uint16 LE)   (1..1024 instruction words)
//   [5..8]   nonce (uint32 LE)        (written to DMEM 0x134 for signature)
//   [9..]    word_count * 4 bytes     (32-bit LE RISC-V instructions -> IMEM[0..N-1])
//   [end-2]  CRC-16/CCITT-FALSE (LE)  (over bytes [2 .. end-3])
//
// Response frame (88 bytes):
//   [0..1]   0x55, 0xAA               (reply header)
//   [2..5]   elapsed_cycles (uint32 LE)
//   [6..85]  20 output words from DMEM 0x200..0x24C (uint32 LE)
//   [86..87] CRC-16/CCITT-FALSE (LE)  (over bytes [2 .. 85])
module top_uart_spice #(parameter BIT_TICKS=868)(
    input clk, BTNC, RsRx, input [1:0] sw,
    output RsTx, output [3:0] led, an, output [6:0] seg, output dp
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

    localparam [4:0]
        HEADER_A    = 5'd0,
        HEADER_B    = 5'd1,
        CMD         = 5'd2,
        LEN_LO      = 5'd3,
        LEN_HI      = 5'd4,
        NONCE       = 5'd5,
        IMEM_BYTE   = 5'd6,
        IMEM_WRITE  = 5'd7,
        CRC_LO      = 5'd8,
        CRC_HI      = 5'd9,
        CLEAR_DMEM  = 5'd10,
        WRITE_NONCE = 5'd11,
        RUN         = 5'd12,
        REPLY_A     = 5'd13,
        REPLY_B     = 5'd14,
        SEND_CYCLES = 5'd15,
        LOAD_WORD   = 5'd16,
        SEND_WORD   = 5'd17,
        SEND_CRC_LO = 5'd18,
        SEND_CRC_HI = 5'd19;

    localparam [7:0] CMD_LOAD_IMEM_AND_RUN = 8'h02;

    reg [4:0]  state=HEADER_A;
    reg        cpu_reset=1, done=0, bad_frame=0, displayed=0;
    reg [10:0] word_count=0;
    reg [9:0]  imem_index=0;
    reg [5:0]  clear_index=0;
    reg [4:0]  output_index=0;
    reg [1:0]  byte_index=0, status=0;
    reg [31:0] buffer_word=0, nonce_word=0, reply_word=0, elapsed_cycles=0;
    reg [31:0] av=0, ri=0, ro=0;
    reg [15:0] crc=16'hffff;
    reg [7:0]  len_lo_byte=0, incoming_crc_lo=0;
    reg [20:0] idle_ticks=0;
    reg [22:0] activity=0;

    wire [31:0] pc, instr, cpu_addr, cpu_wdata, rdata;
    wire        cpu_store;
    wire [1:0]  cpu_size;

    // During CLEAR_DMEM:
    //   clear_index 0      -> 0x014 (DONE flag)
    //   clear_index 1..13  -> 0x100..0x130 (legacy input area, cleared so CPU cannot read stale params)
    //   clear_index 14..33 -> 0x200..0x24C (20 output words)
    reg [31:0] clear_addr;
    always @* begin
        if (clear_index == 6'd0)
            clear_addr = 32'h0000_0014;
        else if (clear_index <= 6'd13)
            clear_addr = 32'h0000_0100 + {26'd0, (clear_index - 6'd1), 2'b00};
        else
            clear_addr = 32'h0000_0200 + {26'd0, (clear_index - 6'd14), 2'b00};
    end

    wire bridge_dmem_we = (state == CLEAR_DMEM || state == WRITE_NONCE) && !freeze;
    wire [31:0] bridge_dmem_addr =
        (state == CLEAR_DMEM)  ? clear_addr :
        (state == WRITE_NONCE) ? 32'h0000_0134 :
                                 {23'd1, 2'b00, output_index, 2'b00}; // 0x200..0x24C
    wire [31:0] bridge_dmem_wdata = (state == WRITE_NONCE) ? nonce_word : 32'd0;

    wire imem_we = cpu_reset && (state == IMEM_WRITE) && !freeze;

    mem_inst_ram imem(
        .clk(clk),
        .we(imem_we),
        .waddr(imem_index),
        .wdata(buffer_word),
        .addr(pc),
        .inst(instr)
    );
    datapath cpu_dp(clk, cpu_reset, pc, instr, cpu_addr, cpu_wdata, cpu_store, rdata, cpu_size);
    mem_data dmem(
        .clk(clk),
        .write_en(cpu_reset ? bridge_dmem_we : cpu_store),
        .addr(cpu_reset ? bridge_dmem_addr : cpu_addr),
        .writedata(cpu_reset ? bridge_dmem_wdata : cpu_wdata),
        .sdsrc(cpu_reset ? 2'b10 : cpu_size),
        .readdata(rdata)
    );

    wire finished = cpu_store && cpu_size==2'b10 && cpu_addr==32'h14 && cpu_wdata==32'h600d;
    assign led = {bad_frame, done && displayed && status==2'd0, |activity, done};
    spice_display display(clk, done && displayed, sw, status, elapsed_cycles, av, ri, ro, seg, dp, an);

    always @* begin
        tx_valid = 1'b1;
        case(state)
            REPLY_A: tx_byte = 8'h55;
            REPLY_B: tx_byte = 8'haa;
            SEND_CYCLES, SEND_WORD: tx_byte = reply_word[7:0];
            SEND_CRC_LO: tx_byte = crc[7:0];
            SEND_CRC_HI: tx_byte = crc[15:8];
            default: begin tx_valid = 1'b0; tx_byte = 8'h00; end
        endcase
    end

    wire in_rx_frame = (state >= HEADER_B && state <= CRC_HI);

    always @(posedge clk) begin
        if (freeze) begin
            state <= HEADER_A;
            cpu_reset <= 1'b1;
            done <= 1'b0;
            displayed <= 1'b0;
            bad_frame <= 1'b0;
            activity <= 23'd0;
            idle_ticks <= 21'd0;
        end else begin
            if (rx_valid || (tx_ready && tx_valid)) activity <= 23'd5000000;
            else if (activity != 23'd0) activity <= activity - 1'b1;

            if (rx_valid || !in_rx_frame) idle_ticks <= 21'd0;
            else idle_ticks <= idle_ticks + 1'b1;

            // 20 ms inter-byte timeout (2,000,000 cycles @ 100 MHz) tolerates USB-UART chunk jitter.
            if ((in_rx_frame && framing_error) || idle_ticks == 21'd2000000) begin
                state <= HEADER_A;
                bad_frame <= 1'b1;
                idle_ticks <= 21'd0;
            end else case(state)
                HEADER_A: if (rx_valid && rx_byte == 8'haa) state <= HEADER_B;
                HEADER_B: if (rx_valid) begin
                    if (rx_byte == 8'h55) begin
                        crc <= 16'hffff;
                        state <= CMD;
                    end else if (rx_byte != 8'haa) begin
                        state <= HEADER_A;
                    end
                end
                CMD: if (rx_valid) begin
                    if (rx_byte == CMD_LOAD_IMEM_AND_RUN) begin
                        crc <= crc_byte(crc, rx_byte);
                        state <= LEN_LO;
                    end else begin
                        bad_frame <= 1'b1;
                        state <= HEADER_A;
                    end
                end
                LEN_LO: if (rx_valid) begin
                    len_lo_byte <= rx_byte;
                    crc <= crc_byte(crc, rx_byte);
                    state <= LEN_HI;
                end
                LEN_HI: if (rx_valid) begin
                    if ({rx_byte, len_lo_byte} == 16'd0 || {rx_byte, len_lo_byte} > 16'd1024) begin
                        bad_frame <= 1'b1;
                        state <= HEADER_A;
                    end else begin
                        word_count <= {rx_byte[2:0], len_lo_byte};
                        crc <= crc_byte(crc, rx_byte);
                        byte_index <= 2'd0;
                        imem_index <= 10'd0;
                        state <= NONCE;
                    end
                end
                NONCE: if (rx_valid) begin
                    nonce_word <= {rx_byte, nonce_word[31:8]};
                    crc <= crc_byte(crc, rx_byte);
                    byte_index <= byte_index + 1'b1;
                    if (byte_index == 2'd3) begin
                        byte_index <= 2'd0;
                        state <= IMEM_BYTE;
                    end
                end
                IMEM_BYTE: if (rx_valid) begin
                    buffer_word <= {rx_byte, buffer_word[31:8]};
                    crc <= crc_byte(crc, rx_byte);
                    byte_index <= byte_index + 1'b1;
                    if (byte_index == 2'd3) begin
                        byte_index <= 2'd0;
                        state <= IMEM_WRITE;
                    end
                end
                IMEM_WRITE: begin
                    // imem_we is asserted in this state; write completes at posedge clk.
                    if ({1'b0, imem_index} + 11'd1 == word_count) begin
                        state <= CRC_LO;
                    end else begin
                        imem_index <= imem_index + 1'b1;
                        state <= IMEM_BYTE;
                    end
                end
                CRC_LO: if (rx_valid) begin
                    incoming_crc_lo <= rx_byte;
                    state <= CRC_HI;
                end
                CRC_HI: if (rx_valid) begin
                    if ({rx_byte, incoming_crc_lo} == crc) begin
                        bad_frame <= 1'b0;
                        done <= 1'b0;
                        displayed <= 1'b0;
                        clear_index <= 6'd0;
                        state <= CLEAR_DMEM;
                    end else begin
                        bad_frame <= 1'b1;
                        state <= HEADER_A;
                    end
                end
                CLEAR_DMEM: begin
                    if (clear_index == 6'd33) begin
                        state <= WRITE_NONCE;
                    end else begin
                        clear_index <= clear_index + 1'b1;
                    end
                end
                WRITE_NONCE: begin
                    cpu_reset <= 1'b0;
                    elapsed_cycles <= 32'd0;
                    state <= RUN;
                end
                RUN: begin
                    elapsed_cycles <= elapsed_cycles + 1'b1;
                    if (finished) begin
                        cpu_reset <= 1'b1;
                        done <= 1'b1;
                        state <= REPLY_A;
                    end else if (elapsed_cycles == 32'd49999) begin
                        cpu_reset <= 1'b1;
                        state <= HEADER_A;
                    end
                end
                REPLY_A: if (tx_ready) state <= REPLY_B;
                REPLY_B: if (tx_ready) begin
                    reply_word <= elapsed_cycles;
                    byte_index <= 2'd0;
                    output_index <= 5'd0;
                    crc <= 16'hffff;
                    state <= SEND_CYCLES;
                end
                LOAD_WORD: begin
                    reply_word <= rdata;
                    state <= SEND_WORD;
                    case(output_index)
                        5'd0:  status <= rdata[1:0];
                        5'd14: av <= rdata;
                        5'd16: ri <= rdata;
                        5'd17: begin ro <= rdata; displayed <= 1'b1; end
                        default: ;
                    endcase
                end
                SEND_CYCLES, SEND_WORD: if (tx_ready) begin
                    crc <= crc_byte(crc, tx_byte);
                    reply_word <= reply_word >> 8;
                    byte_index <= byte_index + 1'b1;
                    if (byte_index == 2'd3) begin
                        if (state == SEND_WORD) output_index <= output_index + 1'b1;
                        state <= (state == SEND_WORD && output_index == 5'd19) ? SEND_CRC_LO : LOAD_WORD;
                    end
                end
                SEND_CRC_LO: if (tx_ready) state <= SEND_CRC_HI;
                SEND_CRC_HI: if (tx_ready) state <= HEADER_A;
                default: begin state <= HEADER_A; cpu_reset <= 1'b1; end
            endcase
        end
    end
endmodule
