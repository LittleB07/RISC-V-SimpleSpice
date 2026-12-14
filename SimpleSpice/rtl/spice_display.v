`timescale 1ns / 1ps
// 4-digit 7-segment display with active-low decimal point (dp, Basys3 V7).
// SW[1:0] modes:
//   00: CPU execution cycles (0000..9999, no decimal point)
//   01: Voltage gain Av with auto-ranging decimal point & minus sign for inverting gain
//       (e.g. CC: 0.985, CE unbypassed: -1.85, CE bypassed: -81.4, CB: 81.45 / 152.3)
//   10: Input resistance Ri in kOhm with auto-ranging decimal point (e.g. 2.400, 67.80, 152.3)
//   11: Output resistance Ro in kOhm with auto-ranging decimal point (e.g. 0.048, 2.150)
// In CUTOFF (status=1) or SATURATION (status=2), modes 01/10/11 show "1---" / "2---".
module spice_display(
    input         clk,
    input         done,
    input  [1:0]  sw,
    input  [1:0]  status,
    input  [31:0] cycles,
    input  [31:0] av,
    input  [31:0] ri,
    input  [31:0] ro,
    output reg [6:0] seg,
    output        dp,
    output [3:0]  an
);
    (* ASYNC_REG="TRUE" *) reg [1:0] sw_meta=0, mode=0;
    always @(posedge clk) begin sw_meta<=sw; mode<=sw_meta; end

    // Stage 1: mux selected value and compute mantissa * 1000 for Av (registered for 100 MHz timing)
    reg [31:0] s1_raw=0;
    reg [1:0]  s1_mode=0;
    reg [33:0] s1_prod=0;
    reg [23:0] s1_mant=0;
    reg [7:0]  s1_exp=0;
    reg        s1_sign=0;

    // Stage 2: shifted 24-bit integer scaled by 1000 (for Av: |Av|*1000; for Ri/Ro: R_ohm = R_kohm*1000)
    reg [23:0] s2_scaled=0;
    reg [1:0]  s2_mode=0;
    reg        s2_sign=0;

    // Stage 3: 24-cycle shift-add-3 binary-to-BCD producing 7 decimal digits (d6..d0 = d6 d5 d4 d3 . d2 d1 d0)
    reg [1:0]  conv_mode=0;
    reg        conv_sign=0;
    reg [23:0] binary=0;
    reg [27:0] bcd=0;
    reg [27:0] adjusted;
    reg [4:0]  remaining=0;

    reg [15:0] digits=16'hffff;
    reg [3:0]  dp_mask=4'b0000; // active-high bit per digit (bit 3=leftmost, bit 0=rightmost)
    reg [16:0] scan=0;

    wire [31:0] mux_raw = (mode == 2'd1) ? av :
                          (mode == 2'd2) ? ri :
                          (mode == 2'd3) ? ro : cycles;
    wire [23:0] mux_mant = {1'b1, mux_raw[22:0]};

    integer i;
    always @* begin
        adjusted = bcd;
        for (i=0; i<7; i=i+1)
            if (bcd[4*i +: 4] >= 4'd5)
                adjusted[4*i +: 4] = bcd[4*i +: 4] + 4'd3;
    end

    // Intermediate combinational shift for Stage 2
    reg [33:0] av_shifted;
    reg [23:0] r_shifted;
    reg [5:0]  av_shift_amt;
    reg [4:0]  r_shift_amt;

    always @* begin
        av_shift_amt = 8'd150 - s1_exp; // valid when 117 <= s1_exp <= 140 (10..33)
        av_shifted   = ((s1_prod >> (av_shift_amt - 6'd1)) + 34'd1) >> 1;
        r_shift_amt  = 8'd150 - s1_exp; // valid when 127 <= s1_exp <= 150 (0..23)
        r_shifted    = (r_shift_amt == 5'd0) ? s1_mant :
                       (((s1_mant >> (r_shift_amt - 5'd1)) + 24'd1) >> 1);
    end

    wire [3:0] d6 = bcd[27:24];
    wire [3:0] d5 = bcd[23:20];
    wire [3:0] d4 = bcd[19:16];
    wire [3:0] d3 = bcd[15:12];
    wire [3:0] d2 = bcd[11:8];
    wire [3:0] d1 = bcd[7:4];
    wire [3:0] d0 = bcd[3:0];

    always @(posedge clk) begin
        scan <= scan + 1'b1;

        // Stage 1
        s1_mode <= mode;
        s1_raw  <= mux_raw;
        s1_mant <= mux_mant;
        s1_exp  <= mux_raw[30:23];
        s1_sign <= (mode == 2'd1) ? mux_raw[31] : 1'b0;
        s1_prod <= mux_mant * 10'd1000;

        // Stage 2
        s2_mode <= s1_mode;
        s2_sign <= s1_sign;
        if (s1_mode == 2'd0) begin
            s2_scaled <= (s1_raw > 32'd9999) ? 24'd9999 : s1_raw[23:0];
        end else if (s1_mode == 2'd1) begin
            // |Av| * 1000
            if (s1_exp < 8'd117)
                s2_scaled <= 24'd0;
            else if (s1_exp >= 8'd141 || av_shifted > 34'd9999000)
                s2_scaled <= 24'd9999000;
            else
                s2_scaled <= av_shifted[23:0];
        end else begin
            // Ri / Ro in Ohms (= kOhm * 1000)
            if (s1_exp < 8'd127)
                s2_scaled <= 24'd0;
            else if (s1_exp >= 8'd151 || r_shifted > 24'd9999000)
                s2_scaled <= 24'd9999000;
            else
                s2_scaled <= r_shifted;
        end

        // Stage 3: Double-dabble BCD + auto-ranging formatter
        if (remaining == 5'd0) begin
            conv_mode <= s2_mode;
            conv_sign <= s2_sign && (s2_scaled != 24'd0);
            binary    <= s2_scaled;
            remaining <= 5'd24;
            bcd       <= 28'd0;

            if (!done) begin
                digits  <= 16'hffff;
                dp_mask <= 4'b0000;
            end else if (conv_mode == 2'd0) begin
                // Cycles: 0000..9999
                digits  <= (|bcd[27:16]) ? 16'h9999 : bcd[15:0];
                dp_mask <= 4'b0000;
            end else if (status != 2'd0) begin
                // CUTOFF (1---) or SATURATION (2---)
                digits  <= {2'b00, status, 12'hfff};
                dp_mask <= 4'b0000;
            end else if (conv_mode == 2'd1 && conv_sign) begin
                // Negative gain: reserve leftmost digit for '-'
                if (d6 != 4'd0) begin
                    digits  <= 16'hf999;        // -999 (saturate)
                    dp_mask <= 4'b0000;
                end else if (d5 != 4'd0) begin
                    digits  <= {4'hf, d5, d4, d3}; // -XXX
                    dp_mask <= 4'b0000;
                end else if (d4 != 4'd0) begin
                    digits  <= {4'hf, d4, d3, d2}; // -XX.X
                    dp_mask <= 4'b0010;
                end else begin
                    digits  <= {4'hf, d3, d2, d1}; // -X.XX
                    dp_mask <= 4'b0100;
                end
            end else begin
                // Positive gain |Av| OR resistance in kOhm (Ri, Ro): 4 digits auto-ranged
                if (d6 != 4'd0) begin
                    digits  <= {d6, d5, d4, d3}; // XXXX
                    dp_mask <= 4'b0000;
                end else if (d5 != 4'd0) begin
                    digits  <= {d5, d4, d3, d2}; // XXX.X
                    dp_mask <= 4'b0010;
                end else if (d4 != 4'd0) begin
                    digits  <= {d4, d3, d2, d1}; // XX.XX
                    dp_mask <= 4'b0100;
                end else begin
                    digits  <= {d3, d2, d1, d0}; // X.XXX
                    dp_mask <= 4'b1000;
                end
            end
        end else begin
            binary    <= binary << 1;
            bcd       <= {adjusted[26:0], binary[23]};
            remaining <= remaining - 1'b1;
        end
    end

    wire [1:0] active_digit = scan[16:15];
    assign an = ~(4'b0001 << active_digit);
    assign dp = ~dp_mask[active_digit]; // Basys3 dp is active-low (0 = lit)

    always @* case (digits[active_digit*4 +: 4])
        4'd0: seg = 7'h40;
        4'd1: seg = 7'h79;
        4'd2: seg = 7'h24;
        4'd3: seg = 7'h30;
        4'd4: seg = 7'h19;
        4'd5: seg = 7'h12;
        4'd6: seg = 7'h02;
        4'd7: seg = 7'h78;
        4'd8: seg = 7'h00;
        4'd9: seg = 7'h10;
        default: seg = 7'h3f; // '-'
    endcase
endmodule
