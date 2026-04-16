`timescale 1ns/1ns

module sequence_test2(
	input wire clk  ,
	input wire rst  ,
	input wire data ,
	output reg flag
);
//*************code***********//
    localparam  IDEL = 'd0,
                s0      = 'd1,
                s1      = 'd2,
                s2      = 'd3;

    reg [3:0] state;
    reg match;

    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            flag <= 0;
            match <= 0;
            state <= IDEL;
        end else begin
            match <= 0;
            case (state)
                IDEL: begin
                    state <= data ? s0 : IDEL;
                end
                s0: begin
                    state <= !data ? s1 : s0;
                end
                s1: begin
                    state <= data ? s2 : s0;
                end
                s2: begin
                    state <= data ? s0 : s1;
                    match <= data;
                end
                
            endcase
            flag <= match;
        end
    end
//*************code***********//
endmodule