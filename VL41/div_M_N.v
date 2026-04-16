`timescale 1ns/1ns

module div_M_N(
 input  wire clk_in,
 input  wire rst,
 output wire clk_out
);
parameter M_N = 8'd87; 
parameter c89 = 8'd24; // 8/9时钟切换点
parameter div_e = 5'd8; //偶数周期
parameter div_o = 5'd9; //奇数周期
//*************code***********//

reg [7:0] cnt;
reg e_o_sel;

reg clk_o;

reg [4:0] target_val;

reg [4:0] cycle_cnt;
reg [4:0] div_cnt;

reg st;
always @(posedge clk_in or negedge rst) begin
    if (!rst) begin
        clk_o <= 0;
        target_val <= div_e - 1;
        cycle_cnt <= 0;
        div_cnt <= div_e - 1;
        st <= 0;
    end else begin
        if (div_cnt == target_val) begin
            div_cnt <= 0;
            clk_o <= !clk_o;
        
            if (st == 0) st <= 1; 
            else begin
                cycle_cnt <= cycle_cnt == 9 ? 0 : cycle_cnt + 1;

                // 需要注意最后cnt==9时，也需要切换
                if (cycle_cnt < 2 || cycle_cnt == 9) begin
                    target_val <= div_e - 1;
                end else begin
                    target_val <= div_o - 1;
                end
            end
            
        end else begin
            div_cnt <= div_cnt + 1;
            if (div_cnt == 3) clk_o <= !clk_o;
            
        end
    end
end

assign clk_out = clk_o;

//*************code***********//
endmodule