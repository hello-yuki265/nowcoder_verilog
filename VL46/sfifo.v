`timescale 1ns/1ns
/**********************************RAM************************************/
module dual_port_RAM #(parameter DEPTH = 16,
					   parameter WIDTH = 8)(
	 input wclk
	,input wenc
	,input [$clog2(DEPTH)-1:0] waddr  //深度对2取对数，得到地址的位宽。
	,input [WIDTH-1:0] wdata      	//数据写入
	,input rclk
	,input renc
	,input [$clog2(DEPTH)-1:0] raddr  //深度对2取对数，得到地址的位宽。
	,output reg [WIDTH-1:0] rdata 		//数据输出
);

reg [WIDTH-1:0] RAM_MEM [0:DEPTH-1];

always @(posedge wclk) begin
	if(wenc)
		RAM_MEM[waddr] <= wdata;
end 

always @(posedge rclk) begin
	if(renc)
		rdata <= RAM_MEM[raddr];
end 

endmodule  

/**********************************SFIFO************************************/
module sfifo#(
	parameter	WIDTH = 8,
	parameter 	DEPTH = 16
)(
	input 					clk		, 
	input 					rst_n	,
	input 					winc	,
	input 			 		rinc	,
	input 		[WIDTH-1:0]	wdata	,

	output reg				wfull	,
	output reg				rempty	,
	output wire [WIDTH-1:0]	rdata
);


	reg [$clog2(DEPTH)-1 : 0] waddr;
	reg [$clog2(DEPTH)-1 : 0] raddr;



	reg [$clog2(DEPTH) : 0] occupy;

	wire wenc;
	wire renc;

	assign wenc = winc & !wfull;
	assign renc = rinc & !rempty;



	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			wfull <= 0;
			rempty <= 1;
			occupy <= 0;
			waddr <= 0;
			raddr <= 0;

		end else begin
			// 这里需要注意要使用wenc/renc，不能直接使用winc/rinc
			if (wenc & !renc) begin
				waddr <= waddr == DEPTH - 1 ? 0 : waddr + 1;
				occupy <= occupy + 1;
				wfull <= (occupy == DEPTH - 1);
				rempty <= 0;
			end else if (!wenc & renc) begin
				raddr <= raddr == DEPTH - 1 ? 0 : raddr + 1;
				occupy <= occupy - 1;
				rempty <= (occupy == 1);
				wfull <= 0;
			end else if (wenc & renc) begin
				waddr <= waddr == DEPTH - 1 ? 0 : waddr + 1;
				raddr <= raddr == DEPTH - 1 ? 0 : raddr + 1;
				occupy <= occupy;
			end 
			

			
			
		end

	end

	dual_port_RAM #(.DEPTH(DEPTH), 
					.WIDTH(WIDTH))
	u_ram (
		.wclk(clk),
		.wenc(wenc),
	    .waddr(waddr),
		.wdata(wdata),  	
		.rclk(clk),
		.renc(renc),
		.raddr(raddr),
		.rdata(rdata)	
	);



endmodule