`timescale 1ns/1ns
module seller1(
	input wire clk  ,
	input wire rst  ,
	input wire d1 ,
	input wire d2 ,
	input wire d3 ,
	
	output reg out1,
	output reg [1:0]out2
);
//*************code***********//
    localparam  [3:0]   s0 = 'd1,
                        s1 = 'd2,
                        s2 = 'd3,
                        s3 = 'd4,
                        s4 = 'd5;
    
    reg [3:0] state;
    reg [7:0] total;

    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            state <= s0;
            out1 <= 0;
            out2 <= 0;
            total <= 0;
        end else begin
            out1 <= 0;
            out2 <= 0;
            case (state)
                s0: begin
                    if (d1) begin
                        state <= s1;
                        total <= 5;
                    end else if (d2) begin
                        state <= s2;
                        total <= 10;
                    end else if (d3) begin
                        state <= s3;
                        total <= 20;
                    end else begin
                        state <= s0;
                        total <= 0;
                    end
                end
                s1: begin
                    if (d1) begin
                        state <= s1;
                        total <= total + 5;
                        if (total == 10) begin
                            state <= s3;
                        end
                    end else if (d2) begin
                        state <= s3;
                        total <= total + 10;
                    end else if (d3) begin
                        state <= s3;
                        total <= total + 20;
                    end
                end
                s2: begin
                    if (d1) begin
                        state <= s3;
                        total <= total + 5;
                    end else if (d2) begin
                        state <= s3;
                        total <= total + 10;
                    end else if (d3) begin
                        state <= s3;
                        total <= total + 20;
                    end
                end
                s3: begin
                    out1 <= 1;
                    if (total == 15) out2 <= 0;
                    else if (total == 20) out2 <= 1;
                    else if (total == 25) out2 <= 2;
                    else if (total == 30) out2 <= 3;

                    total <= 0;
                    state <= s0;
                end

            endcase
        end
    end
//*************code***********//
endmodule