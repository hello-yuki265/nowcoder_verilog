`timescale 1ns/1ps
module clk_divider_tb;

    // Parameters
    localparam  dividor = 5;

    //Ports
    reg clk_in;
    reg rst_n;
    wire clk_out;

    initial begin   
        clk_in = 0;
        rst_n = 0;
        $dumpfile("clk_divider_tb.vcd");        
        $dumpvars(0, clk_divider_tb);
        #10 rst_n = 1;
        #20000 
        $finish(); 
    end

    clk_divider # (
        .dividor(dividor)
    )
    clk_divider_inst (
        .clk_in(clk_in),
        .rst_n(rst_n),
        .clk_out(clk_out)
    );

    always #5  clk_in = ! clk_in ;

endmodule