// 8N1, LSB first. Verify the start and stop bits at their centers.
module uart_rx #(parameter BIT_TICKS=868)(
    input clk, reset, rx, output reg [7:0] data, output reg valid, framing_error
);
    (* ASYNC_REG="TRUE" *) reg meta=1, sample=1;
    always @(posedge clk) begin meta <= rx; sample <= meta; end
    reg [3:0] phase=0;
    reg [9:0] ticks=0;
    reg [7:0] bits;
    always @(posedge clk) begin
        valid <= 0;
        framing_error <= 0;
        if (reset) phase <= 0;
        else if (phase==0) begin
            if (!sample) begin phase <= 1; ticks <= BIT_TICKS/2-1; end
        end else if (ticks!=0) ticks <= ticks-1'b1;
        else begin
            ticks <= BIT_TICKS-1;
            case (phase)
                1: phase <= sample ? 0 : 2;
                10: begin
                    data <= bits;
                    valid <= sample;
                    framing_error <= !sample;
                    phase <= 0;
                end
                default: begin bits <= {sample,bits[7:1]}; phase <= phase+1'b1; end
            endcase
        end
    end
endmodule
