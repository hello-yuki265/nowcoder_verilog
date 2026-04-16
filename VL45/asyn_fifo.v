`timescale 1ns/1ns

/***************************************RAM*****************************************/
module dual_port_RAM #(parameter DEPTH = 16,
			   parameter WIDTH = 8)(
	 input wclk
	,input wenc
	,input [$clog2(DEPTH)-1:0] wbin  //深度对2取对数，得到地址的位宽。
	,input [WIDTH-1:0] wdata       	//数据写入
	,input rclk
	,input renc
	,input [$clog2(DEPTH)-1:0] raddr  //深度对2取对数，得到地址的位宽。
	,output reg [WIDTH-1:0] rdata 		//数据输出
);

reg [WIDTH-1:0] RAM_MEM [0:DEPTH-1];

always @(posedge wclk) begin
	if(wenc)
		RAM_MEM[wbin] <= wdata;
end 

always @(posedge rclk) begin
	if(renc)
		rdata <= RAM_MEM[raddr];
end 

endmodule  

/***************************************AFIFO*****************************************/
module asyn_fifo#(
	parameter	WIDTH = 8,
	parameter  	DEPTH = 16
)(
	input  			wclk	, 
	input  			rclk	,   
	input  			wrstn	,
	input			rrstn	,
	input  			winc	,
	input 			rinc	,
	input 		[WIDTH-1:0]	wdata	,

	output wire			wfull	,
	output wire			rempty	,
	output wire [WIDTH-1:0]	rdata
);

    wire fifo_full_w_val;
    wire fifo_empty_r_val;


    // ======================
    // 变量定义
    // ======================
    localparam ADDR_W = $clog2(DEPTH) + 1;

    // ========================
    // 写逻辑
    // ========================
    // -----------------------
    // 写逻辑变量
    // -----------------------
    wire  [ADDR_W - 2 : 0]   waddr      ; //RAM物理地址
    reg   [ADDR_W - 1 : 0]   wbin       ; //RAM物理地址+1位指示
    reg   [ADDR_W - 1 : 0]   wptr       ; //写指针
    wire  [ADDR_W - 1 : 0]   wbin_next  ; //下一个写地址
    wire  [ADDR_W - 1 : 0]  wgray_next ; //下一个写指针
    reg   [ADDR_W - 1 : 0]  rptr_sync ;  //同步得到的读指针
    reg   fifo_full;
    wire  wenc;
    always @(posedge wclk or negedge wrstn) begin
        if (!wrstn) begin
            wbin <= 0;
            wptr <= 0;
        end else begin
            wbin <= wbin_next;
            wptr <= wgray_next;
        end
    end

    assign waddr = wbin[ADDR_W - 2 : 0];
    assign wbin_next = wbin + (winc & !fifo_full);
    assign wgray_next = (wbin_next>>1) ^ wbin_next;
    assign wenc = (winc & !fifo_full);


    // -----------------------
    // fifo满信号，写地址格雷码与读地址格雷码高2位相反，其他全部相等，此时满
    // -----------------------
    
    assign fifo_full_w_val = (wgray_next == {~rptr_sync[ADDR_W-1 : ADDR_W-2], rptr_sync[ADDR_W-3 : 0]});

    always @(posedge wclk or negedge wrstn) begin
        if (!wrstn) begin
            fifo_full <= 0;
        end else begin
            fifo_full <= fifo_full_w_val;
        end
    end

    // ===================
    // 读逻辑
    // ====================
    // -----------------------
    // 读逻辑变量
    // -----------------------
    wire [ADDR_W - 2 : 0] raddr;
    reg [ADDR_W - 1 : 0] rbin;
    reg [ADDR_W - 1 : 0] rptr;
    wire [ADDR_W - 1 : 0] rbin_next;
    wire [ADDR_W - 1 : 0] rgray_next;
    reg [ADDR_W - 1 : 0] wptr_sync;
    reg fifo_empty;
    wire renc;

    always @(posedge rclk or negedge rrstn) begin
        if (!rrstn) begin
            rbin <= 0;
            rptr <= 0;
        end else begin
            rbin <= rbin_next;
            rptr <= rgray_next;
        end
    end

    assign raddr = rbin[ADDR_W - 2 : 0];
    assign rbin_next = rbin + (rinc & !fifo_empty);
    assign rgray_next = (rbin_next>>1) ^ rbin_next;
    assign renc = (rinc & !fifo_empty);

    // -----------------------
    // fifo空信号，写地址格雷码与读地址格雷码相等
    // -----------------------
    assign fifo_empty_r_val = (rgray_next == wptr_sync);

    always @(posedge rclk or negedge rrstn) begin
        if (!rrstn) begin
            fifo_empty <= 1;
        end else begin
            fifo_empty <= fifo_empty_r_val;
        end
    end


    // =========================
    // 跨时钟域2级同步
    // =========================
    reg [ADDR_W - 1 : 0] rptr_sync_r;
    always @(posedge wclk or negedge wrstn) begin
        if (!wrstn) begin
            rptr_sync_r <= 0;
            rptr_sync <= 0;
        end else begin
            rptr_sync_r <= rptr;
            rptr_sync <= rptr_sync_r;
        end
    end

    reg [ADDR_W - 1 : 0] wptr_sync_r;
    always @(posedge rclk or negedge rrstn) begin
        if (!rrstn) begin
            wptr_sync_r <= 0;
            wptr_sync <= 0;
        end else begin
            wptr_sync_r <= wptr;
            wptr_sync <= wptr_sync_r;
        end
    end


    dual_port_RAM # (
    .DEPTH(DEPTH),
    .WIDTH(WIDTH)
    )
    dual_port_RAM_inst (
        .wclk(wclk),
        .wenc(wenc),
        .wbin(waddr),
        .wdata(wdata),
        .rclk(rclk),
        .renc(renc),
        .raddr(raddr),
        .rdata(rdata)
    );

    assign wfull = fifo_full;
    assign rempty = fifo_empty;








endmodule
