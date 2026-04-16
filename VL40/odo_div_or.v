`timescale 1ns/1ns

module odo_div_or
   (
    input    wire  rst ,
    input    wire  clk_in,
    output   wire  clk_out7
    );

//*************code***********//

reg clk7_p;
reg clk7_n;

reg [3:0] cnt_p;
reg [3:0] cnt_n;

always @(posedge clk_in or negedge rst) begin
    if (!rst) begin
        cnt_p <= 0;
        clk7_p <= 0;
    end else begin
        cnt_p <= cnt_p == 6 ? 0 : cnt_p + 1;
        clk7_p <= (cnt_p == 3 || cnt_p == 6) ? ~clk7_p : clk7_p;
    end

end

always @(negedge clk_in or negedge rst) begin
    if (!rst) begin
        cnt_n <= 0;
        clk7_n <= 0;
    end else begin
        cnt_n <= cnt_n == 6 ? 0 : cnt_n + 1;
        clk7_n <= (cnt_n == 3 || cnt_n == 6) ? ~clk7_n : clk7_n;
    end

end

assign clk_out7 = clk7_p | clk7_n;

//*************code***********//
endmodule