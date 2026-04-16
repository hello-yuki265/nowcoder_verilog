`timescale 1ns/1ns


module signal_generator(
	input clk,
	input rst_n,
	input [1:0] wave_choise,
	output reg [4:0]wave
	);

	reg [5:0] cnt;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			cnt <= 0;
			wave <= 0;
		end else begin
			cnt <= cnt + 1;
			if (wave_choise == 0) begin
				wave <= cnt[4:0] > 5'b01000 ? 5'b10100 : 5'b00000;
			end else if (wave_choise == 1) begin
				wave <= cnt[4:0];
			end else begin
				wave <= cnt > 6'b100000 ? 6'b111111 - cnt : cnt;
			end

		end

	end

  
endmodule