`timescale 1ns/1ns

module seller2(
	input wire clk  ,
	input wire rst  ,
	input wire d1 ,
	input wire d2 ,
	input wire sel ,
	
	output reg out1,
	output reg out2,
	output reg out3
);
//*************code***********//
reg sel_r;
localparam  s0 = 'd0,
            s1 = 'd1,
            s2 = 'd2,
            s3 = 'd3,
            s4 = 'd4,
            s5 = 'd5;
reg [3:0] state;
reg [7:0] total;

always @(posedge clk or negedge rst) begin
    if (!rst) begin
        state <= s0;
        {out1, out2, out3} <= 3'b0;
        total <= 0;

    end else begin
        {out1, out2, out3} <= 3'b0;
        case (state)
            s0: begin
                sel_r <= sel;
                if (d1) begin
                    state <= s1;
                    total <= 5;
                end else if (d2) begin
                    state <= s1;
                    total <= 10;
                end
            end
            s1: begin
                if (d1) begin
                    total <= total + 5;
                    if (sel_r == 0 && total >= 10) begin
                        state <= s2;
                    end else if (sel_r == 1 && total >= 20) begin
                        state <= s2;
                    end
                end else if (d2) begin
                    total <= total + 10;
                    if (sel_r == 0 && total >= 5) begin
                        state <= s2;
                    end else if (sel_r == 1 && total >= 15) begin
                        state <= s2;
                    end
                end
            end
            s2: begin
                if (sel_r == 0) begin
                    out1 <= 1;
                    if (total == 15) out3 <= 0;
                    else out3 <= 1;
                end else if (sel_r == 1) begin
                    out2 <= 1;
                    if (total == 25) out3 <= 0;
                    else out3 <= 1;
                end
                state <= s0;
            end

        endcase
    end
end

//*************code***********//
endmodule

// //更好的解法
// module seller2(
//     input wire clk  ,
//     input wire rst  ,
//     input wire d1 , // 0.5元，即 1 个单位
//     input wire d2 , // 1.0元，即 2 个单位
//     input wire sel , // 0: 1.5元(3单位), 1: 2.5元(5单位)
    
//     output reg out1,
//     output reg out2,
//     output reg out3 // 找零 0.5元 (1单位)
// );

// // 核心思路：将所有的金额转换为以 0.5元 为基础单位 (0.5元=1, 1元=2)
// reg  [2:0] cnt; // 当前已投币总额 (最大为 6，即 3.0元，3位位宽足够)
// wire [2:0] cost; 
// wire [2:0] add_val;
// wire [2:0] next_cnt;

// // 组合逻辑计算当前需要的花费和本次投入的硬币
// assign cost = (sel == 0) ? 3'd3 : 3'd5;
// assign add_val = d1 ? 3'd1 : (d2 ? 3'd2 : 3'd0);
// // 提前计算加上本次投币后的总额，避免非阻塞赋值带来的滞后判断
// assign next_cnt = cnt + add_val;

// always @(posedge clk or negedge rst) begin
//     if (!rst) begin
//         cnt <= 3'd0;
//         {out1, out2, out3} <= 3'b0;
//     end else begin
//         // 默认输出为 0 (清零上一周期的脉冲)
//         {out1, out2, out3} <= 3'b0;
        
//         if (next_cnt >= cost) begin
//             // 钱够了，出饮料
//             if (sel == 0) out1 <= 1'b1;
//             else          out2 <= 1'b1;
            
//             // 判断是否需要找零 (题目说找零只会是0.5元，即超出1个单位)
//             if (next_cnt > cost) out3 <= 1'b1;
            
//             // 交易完成，计数器清零，准备下一次
//             cnt <= 3'd0; 
//         end else begin
//             // 钱不够，继续累加
//             cnt <= next_cnt;
//         end
//     end
// end

// endmodule