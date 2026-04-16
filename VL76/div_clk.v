`timescale 1ns/1ns

module clk_divider
    #(parameter dividor = 5)
( 	input clk_in,
	input rst_n,
	output clk_out
);

	localparam cnt_thr = (dividor) >> 1;

	reg [2:0] cnt_p;
	reg clk_p;
	always @(posedge clk_in or negedge rst_n) begin
		if (!rst_n) begin
			cnt_p <= 0;
			clk_p <= 0;
		end else begin
			cnt_p <= (cnt_p == dividor - 1) ? 0 : cnt_p + 1;
			if (cnt_p < cnt_thr) begin
				clk_p <= 1;
			end else begin
				clk_p <= 0;
			end
		end

	end

	reg [2:0] cnt_n;
	reg clk_n;
	always @(negedge clk_in or negedge rst_n) begin
		if (!rst_n) begin
			cnt_n <= 0;
			clk_n <= 0;
		end else begin
			cnt_n <= (cnt_n == dividor - 1) ? 0 : cnt_n + 1;
			if (cnt_n < cnt_thr) begin
				clk_n <= 1;
			end else begin
				clk_n <= 0;
			end
		end
	end


	assign clk_out = clk_p | clk_n;
    
endmodule