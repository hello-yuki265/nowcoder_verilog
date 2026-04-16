`timescale 1ns/1ns

module width_24to128(
	input 				clk 		,   
	input 				rst_n		,
	input				valid_in	,
	input	[23:0]		data_in		,
 
 	output	reg			valid_out	,
	output  reg [127:0]	data_out
);

	reg [119:0] buffer;
	reg [$clog2(144)-1 : 0] cnt;


	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			buffer <= 0;
		end else begin
			if (valid_in) begin
				buffer <= {buffer[95:0], data_in};
				
			end
		end

	end

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			cnt <= 0;
			data_out <= 0;
			valid_out <= 0;
		end else begin
			if (valid_in) begin
				cnt <= cnt + 24;
                if (cnt + 24 >= 128) begin
                    cnt <= cnt - 128 + 24;
                    valid_out <= 1;
                    case (cnt) 
                        8'd120: data_out <= {buffer[119 : 0], data_in[23 -: 8]};
                        8'd112: data_out <= {buffer[111 : 0], data_in[23 -: 16]};
                        8'd104: data_out <= {buffer[105 : 0], data_in[23 -: 24]};
                    endcase
                    
                end
			end

			// if (cnt >= 128) begin
			// 	cnt <= cnt - 128;
			// 	valid_out <= 1;
			// 	data_out <= buffer[cnt-1 -: 128];
			// end

			if (valid_out) valid_out <= 0;
		end
	end
endmodule
