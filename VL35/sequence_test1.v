`timescale 1ns/1ns

module sequence_test1(
	input wire clk  ,
	input wire rst  ,
	input wire data ,
	output reg flag
);
//*************code***********//
    localparam  IDEL = 5'd0,
                s0   = 5'd1,
                s1   = 5'd2,
                s2   = 5'd3,
                s3   = 5'd4,
                s4   = 5'd5;
    reg [3:0] state;
    reg match;
    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            state <= IDEL;
            flag <= 0;
            match <= 0;
        end else begin
            flag <= 0;
            case (state) 
                IDEL: begin
                    match <= data ? 1 : 0;
                    state <= data ? s0 : IDEL;
                end
                s0: begin
                    match <= match ? (!data ? 1 : 0) : 0;
                    state <= s1;
                end
                s1: begin
                    match <= match ? (data ? 1 : 0) : 0;
                    if (data == 1) state <= s2;
                end
                s2: begin
                    match <= match ? (data ? 1 : 0) : 0;
                    state <= s3;
                end
                s3: begin
                    match <= match ? (data ? 1 : 0) : 0;
                    flag <= match ? (data ? 1 : 0) : 0;
                    state <= IDEL;
                end
            endcase
        end
    end 

//*************code***********//
endmodule
