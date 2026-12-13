// Decimal conversion runs over 20 clocks. rr values are displayed in 100 ohm units.
module spice_display(input clk, done, input [1:0] sw, status,
    input [31:0] cycles, av, ri, ro, output reg [6:0] seg, output [3:0] an);
    (* ASYNC_REG="TRUE" *) reg [1:0] sw_meta=0, mode=0;
    always @(posedge clk) begin sw_meta<=sw; mode<=sw_meta; end
    reg [31:0] raw;
    reg [1:0] raw_mode, integer_mode, converting_mode;
    reg [19:0] magnitude, binary;
    reg [23:0] bcd, adjusted;
    reg [4:0] remaining=0;
    reg [15:0] digits=16'hffff;
    reg [16:0] scan=0;
    integer i;
    always @* begin
        adjusted=bcd;
        for (i=0;i<6;i=i+1)
            if (bcd[4*i+:4]>=5) adjusted[4*i+:4]=bcd[4*i+:4]+3;
    end
    always @(posedge clk) begin
        scan<=scan+1'b1;
        raw_mode<=mode;
        case (mode)
            1: raw<=av;
            2: raw<=ri;
            3: raw<=ro;
            default: raw<=cycles;
        endcase
        integer_mode<=raw_mode;
        if (raw_mode==0) magnitude<=raw[19:0];
        else if (raw[30:23]<127) magnitude<=0;
        else if (raw[30:23]>=147) magnitude<=20'd999999;
        else magnitude<={1'b1,raw[22:0]} >> (8'd150-raw[30:23]);
        if (remaining==0) begin
            converting_mode<=integer_mode;
            binary<=magnitude>999999 ? 20'd999999 : magnitude;
            remaining<=20;
            bcd<=0;
            if (!done) digits<=16'hffff;
            else case (converting_mode)
                0: digits<=|bcd[23:16] ? 16'h9999 : bcd[15:0];
                1: digits<={2'b0,status,(status!=0 ? 12'hfff :
                                        |bcd[23:12] ? 12'h999 : bcd[11:0])};
                default: digits<=status==0 ? bcd[23:8] : 16'hffff;
            endcase
        end else begin
            binary<=binary<<1;
            bcd<={adjusted[22:0],binary[19]};
            remaining<=remaining-1'b1;
        end
    end
    assign an=~(4'b0001 << scan[16:15]);
    always @* case (digits[scan[16:15]*4+:4])
        0:seg=7'h40; 1:seg=7'h79; 2:seg=7'h24; 3:seg=7'h30; 4:seg=7'h19;
        5:seg=7'h12; 6:seg=7'h02; 7:seg=7'h78; 8:seg=7'h00; 9:seg=7'h10;
        default:seg=7'h3f; // dash
    endcase
endmodule
