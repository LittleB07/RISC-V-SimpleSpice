`timescale 1ns/1ps
// Full wire-level testbench for Plan B (LOAD_IMEM_AND_RUN).
// Drives real 115200 bps serial waveforms into top_uart_spice and compares
// every output word & cycle count against a direct CPU reference instance.
module tb_uart_spice;
    localparam TICKS = 20; // Fast sim baud (hardware default in top_uart_spice is 868 for 115200 bps)
    localparam integer BIT_NS = TICKS * 10;
    localparam MAX_FRAME_BYTES = 4120; // 2 header + 1 cmd + 2 len + 4 nonce + 4096 imem + 2 crc
    localparam NUM_FRAMES = 2;

    reg clk=0, btn=1, serial_in=1, direct_reset=1;
    reg [1:0] sw=0;
    wire serial_out, direct_done;
    wire [3:0] leds, an;
    wire [6:0] seg;
    wire dp;
    always #5 clk = ~clk;

    top_uart_spice #(.BIT_TICKS(TICKS)) board(clk, btn, serial_in, sw, serial_out, leds, an, seg, dp);
    top #(.BOARD_INPUT(0)) direct(.clk(clk), .reset(direct_reset), .sw(9'b0),
                                  .seg(), .an(), .led(direct_done));

    reg [7:0]  stimulus [0:NUM_FRAMES*MAX_FRAME_BYTES-1];
    reg [31:0] frame_len [0:NUM_FRAMES-1];
    reg [7:0]  received [0:87];
    reg        reject_window=0, saw_activity=0;
    integer    fd, i, j, k, base, flen, nwords, expected_cycles;
    reg [31:0] word_value, nonce, expected_signature;

    always @(posedge clk) begin
        if (reject_window && (serial_out !== 1 || !board.cpu_reset))
            $fatal(1, "Rejected request started TX or CPU");
        if (leds[1]) saw_activity <= 1;
    end

    task send_byte(input [7:0] b);
        integer bitno;
        begin
            serial_in = 0; repeat(TICKS) @(negedge clk);
            for (bitno=0; bitno<8; bitno=bitno+1) begin
                serial_in = b[bitno]; repeat(TICKS) @(negedge clk);
            end
            serial_in = 1; repeat(TICKS) @(negedge clk);
        end
    endtask

    task send_frame(input integer offset, input integer length, input integer corrupt);
        integer n;
        begin
            @(negedge clk);
            for (n=0; n<length; n=n+1)
                send_byte(stimulus[offset+n] ^ (n == length-1 && corrupt ? 8'h01 : 8'h00));
        end
    endtask

    task get_byte(output [7:0] b);
        integer n;
        begin
            @(negedge serial_out); #(BIT_NS/2);
            if (serial_out !== 0) $fatal(1, "TX start bit");
            for (n=0; n<8; n=n+1) begin #(BIT_NS); b[n] = serial_out; end
            #(BIT_NS); if (serial_out !== 1) $fatal(1, "TX stop bit");
        end
    endtask

    function [31:0] sent_word(input integer n);
        sent_word = {stimulus[n+3], stimulus[n+2], stimulus[n+1], stimulus[n]};
    endfunction

    function [31:0] result_word(input integer n);
        result_word = {received[n+3], received[n+2], received[n+1], received[n]};
    endfunction

    task run_direct(input integer offset, input integer words_cnt);
        integer n;
        begin
            @(negedge clk); direct_reset = 1;
            for (n=0; n<words_cnt; n=n+1)
                direct.imem.RAM[n] = sent_word(offset + 9 + 4*n);
            // Clear DMEM input/output/done and set nonce only (same as UART bridge)
            direct.dmem.RAM[5] = 32'd0;
            for (n=64; n<77; n=n+1) direct.dmem.RAM[n] = 32'd0;
            direct.dmem.RAM[77] = sent_word(offset + 5);
            for (n=128; n<148; n=n+1) direct.dmem.RAM[n] = 32'd0;
            repeat(5) @(negedge clk); direct_reset = 0;
            expected_cycles = 0;
            while (direct_done !== 1 && expected_cycles < 50000) begin
                @(posedge clk); #1; expected_cycles = expected_cycles + 1;
            end
            if (!direct_done || expected_cycles !== direct.elapsed_cycles)
                $fatal(1, "Direct CPU timeout");
        end
    endtask

    initial begin
        #1;
        $readmemh("frame_lengths.hex", frame_len);
        $readmemh("requests.hex", stimulus);
        fd = $fopen("responses.hex", "w");
        if (!fd) $fatal(1, "Cannot create capture");

        repeat(8) @(negedge clk);
        // 1. Frozen (BTNC=1) must ignore frame
        reject_window = 1;
        send_frame(0, frame_len[0], 0);
        repeat(3000) @(negedge clk);
        if (leds[0] !== 0) $fatal(1, "Frozen CPU reported done");

        // 2. Corrupted CRC must set bad_frame (leds[3]) and not run CPU
        btn = 0; repeat(16) @(negedge clk);
        send_frame(0, frame_len[0], 1);
        repeat(3000) @(negedge clk);
        if (leds[3] !== 1 || leds[0] !== 0) $fatal(1, "Bad CRC handling failed");
        reject_window = 0;

        // 3. Send NUM_FRAMES distinct dynamically-compiled IMEM frames back-to-back
        base = 0;
        for (j=0; j<NUM_FRAMES; j=j+1) begin
            flen = frame_len[j];
            nwords = {stimulus[base+4], stimulus[base+3]};
            fork
                run_direct(base, nwords);
                send_frame(base, flen, 0);
                begin for (i=0; i<88; i=i+1) get_byte(received[i]); end
            join
            if (received[0] !== 8'h55 || received[1] !== 8'haa ||
                result_word(2) !== expected_cycles)
                $fatal(1, "Header or cycle count mismatch on frame %0d: got %0d exp %0d",
                       j, result_word(2), expected_cycles);
            for (i=0; i<20; i=i+1) begin
                word_value = result_word(6 + i*4);
                if (word_value !== direct.dmem.RAM[128+i] || (^word_value) === 1'bx)
                    $fatal(1, "Output %0d differs on frame %0d: UART=%h CPU=%h",
                           i, j, word_value, direct.dmem.RAM[128+i]);
            end
            nonce = sent_word(base + 5);
            expected_signature = nonce ^ direct.dmem.RAM[128] ^ direct.dmem.RAM[142] ^
                                 direct.dmem.RAM[144] ^ direct.dmem.RAM[145] ^ 32'h53504345;
            if (result_word(82) !== expected_signature || leds[0] !== 1 || leds[3] !== 0 ||
                leds[2] !== (direct.dmem.RAM[128] == 0) || !saw_activity)
                $fatal(1, "CPU signature or LEDs mismatch on frame %0d", j);
            for (i=0; i<88; i=i+1) $fdisplay(fd, "%02x", received[i]);
            $display("UART_IMEM_MATCH frame=%0d words=%0d cycles=%0d signature=%08h",
                     j, nwords, expected_cycles, expected_signature);
            base = base + flen;
            repeat(TICKS) @(negedge clk);
        end
        $fclose(fd);
        $display("UART_WAVEFORM_PASS");
        $finish;
    end

    initial begin #300000000; $fatal(1, "UART test timed out"); end
endmodule
