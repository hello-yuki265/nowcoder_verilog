`timescale 1ns/1ns

module tb_sfifo();

parameter	WIDTH = 8;
parameter 	DEPTH = 16;

reg 				clk;
reg 				rst_n;
reg 				winc;
reg 				rinc;
reg 		[WIDTH-1:0]	wdata;

wire				wfull;
wire				rempty;
wire	[WIDTH-1:0]	rdata;

initial begin
	clk = 0;
	forever #5 clk = ~clk;
end

initial begin
	rst_n = 0;
	winc = 0;
	rinc = 0;
	wdata = 0;
	#20;
	rst_n = 1;
	#10;
	
	fifo_write(8'hAA);
	fifo_write(8'hBB);
	fifo_write(8'hCC);
	fifo_write(8'hDD);
	
	fifo_read();
	fifo_read();
	fifo_read();
	
	fifo_write(8'h11);
	fifo_write(8'h22);
	fifo_write(8'h33);
	fifo_write(8'h44);
	fifo_write(8'h55);
	fifo_write(8'h66);
	fifo_write(8'h77);
	fifo_write(8'h88);
	fifo_write(8'h99);
	fifo_write(8'h00);
	fifo_write(8'hEE);
	fifo_write(8'hFF);
	fifo_write(8'h12);
	fifo_write(8'h34);
	fifo_write(8'h56);
	fifo_write(8'h78);
	fifo_write(8'h9A);
	
	repeat(20) begin
		fifo_read();
	end
	
	#100;
	$finish;
end

task fifo_write;
	input [WIDTH-1:0] data;
	begin
		@(posedge clk);
		if (!wfull) begin
			winc = 1;
			wdata = data;
			@(posedge clk);
			winc = 0;
			wdata = 0;
		end
		
	end
endtask

task fifo_read;
	begin
		@(posedge clk);
		while(rempty) begin
			@(posedge clk);
		end
		rinc = 1;
		@(posedge clk);
		rinc = 0;
		#1
		$display("read data: %0d", rdata);
	end
endtask

sfifo #(
	.WIDTH(WIDTH),
	.DEPTH(DEPTH)
) u_sfifo (
	.clk	(clk),
	.rst_n	(rst_n),
	.winc	(winc),
	.rinc	(rinc),
	.wdata	(wdata),
	.wfull	(wfull),
	.rempty	(rempty),
	.rdata	(rdata)
);

initial begin
	$dumpfile("tb_sfifo.vcd");
	$dumpvars(0, tb_sfifo);
end

endmodule
