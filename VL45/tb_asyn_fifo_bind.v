`timescale 1ns/1ns

module tb_asyn_fifo_bind;
    reg wclk;
    reg wrstn;
    reg winc;
    reg [7:0] wdata;
    wire wfull;

    reg rclk;
    reg rrstn;
    reg rinc;
    wire [7:0] rdata;
    wire rempty;

    asyn_fifo #(
        .WIDTH(8),
        .DEPTH(16)
    ) uut (
        .wclk(wclk),
        .rclk(rclk),
        .wrstn(wrstn),
        .rrstn(rrstn),
        .winc(winc),
        .rinc(rinc),
        .wdata(wdata),
        .wfull(wfull),
        .rempty(rempty),
        .rdata(rdata)
    );

    initial begin
        wclk = 1'b0;
        forever #5 wclk = ~wclk;
    end

    initial begin
        rclk = 1'b0;
        forever #7 rclk = ~rclk;
    end

    initial begin
        wrstn = 1'b0;
        rrstn = 1'b0;
        winc  = 1'b0;
        rinc  = 1'b0;
        wdata = 8'd0;

        #20;
        wrstn = 1'b1;
        rrstn = 1'b1;
        #20;

        $display("=== Test 1: Empty state check ===");
        #10;

        $display("=== Test 2: Write data ===");
        repeat(8) begin
            @(posedge wclk);
            winc  = 1'b1;
            wdata = wdata + 8'd10;
            @(posedge wclk);
            winc  = 1'b0;
            #10;
        end

        $display("=== Test 3: Read data ===");
        repeat(8) begin
            @(posedge rclk);
            rinc = 1'b1;
            @(posedge rclk);
            rinc = 1'b0;
            #10;
            $display("Read data: %0d", rdata);
        end

        $display("=== Test 4: Full state check ===");
        winc  = 1'b1;
        wdata = 8'd100;
        repeat(16) @(posedge wclk);
        winc  = 1'b0;
        #10;

        $display("=== Test 5: Write when full ===");
        winc  = 1'b1;
        wdata = 8'd200;
        @(posedge wclk);
        winc  = 1'b0;
        #10;

        $display("=== Test 6: Read until empty ===");
        rinc = 1'b1;
        repeat(16) @(posedge rclk);
        rinc = 1'b0;
        #10;

        $display("=== Test 7: Read when empty ===");
        rinc = 1'b1;
        @(posedge rclk);
        rinc = 1'b0;
        #100;

        $finish;
    end

    initial begin
        $monitor("Time: %0t, winc: %b, rinc: %b, wdata: %0d, rdata: %0d, wfull: %b, rempty: %b",
                 $time, winc, rinc, wdata, rdata, wfull, rempty);
    end

    initial begin
        $dumpfile("tb_asyn_fifo_bind.vcd");
        $dumpvars(0, tb_asyn_fifo_bind);
    end

endmodule
