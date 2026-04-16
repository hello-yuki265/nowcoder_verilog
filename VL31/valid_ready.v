`timescale 1ns/1ns

module valid_ready(
	input 				clk 		,   
	input 				rst_n		,
	input		[7:0]	data_in		,
	input				valid_a		,
	input	 			ready_b		,
 
 	output		 		ready_a		,
 	output	reg			valid_b		,
	output  reg [9:0] 	data_out
);


	localparam [3:0] IDLE = 0;
	localparam [3:0] s0 = 1;
	localparam [3:0] s1 = 2;

	reg [3:0] state;
	reg [3:0] cnt;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			state <= s0;
			valid_b <= 0;
			data_out <= 0;
			cnt <= 0;
		end else begin
			case (state) 
				s0: begin
					if (valid_a & ready_a) begin
						data_out <= data_out + data_in;
						
						cnt <= cnt + 1;
						if (cnt == 2) begin
							state <= s1;
						end
					end

				end
				s1: begin
					if (valid_a & ready_a) begin
						data_out <= data_out + data_in;
						valid_b <= 1;
						
						cnt <= 0;
					end
					if (valid_b & ready_b) begin
						if (valid_a) begin
							data_out <= data_in;
                            cnt <= cnt + 1;
                        end else begin
                            data_out <= 0;
                        end
						valid_b <= 0;

						state <= s0;
					end
				end
			endcase
		end
	end

	assign ready_a = ~(valid_b & ~ready_b);

endmodule