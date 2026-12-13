module uart_tx #(parameter BIT_TICKS=868)(
    input clk, reset, valid, input [7:0] data, output ready, tx
);
    reg [9:0] bits=10'h3ff;
    reg [3:0] remaining=0;
    reg [9:0] ticks;
    assign ready = remaining==0;
    assign tx = bits[0];
    always @(posedge clk) begin
        if (reset) begin remaining <= 0; bits <= 10'h3ff; end
        else if (ready) begin
            if (valid) begin
                bits <= {1'b1,data,1'b0};
                remaining <= 10;
                ticks <= BIT_TICKS-1;
            end
        end else if (ticks!=0) ticks <= ticks-1'b1;
        else begin
            bits <= {1'b1,bits[9:1]};
            remaining <= remaining-1'b1;
            ticks <= BIT_TICKS-1;
        end
    end
endmodule
