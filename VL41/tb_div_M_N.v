`timescale 1ns/1ns

module tb_div_M_N;
    // 输入信号
    reg clk_in;
    reg rst;
    
    // 输出信号
    wire clk_out;
    
    // 实例化被测试模块
    div_M_N uut (
        .clk_in(clk_in),
        .rst(rst),
        .clk_out(clk_out)
    );
    
    // 时钟生成 (100MHz)
    initial begin
        clk_in = 0;
        forever #5 clk_in = ~clk_in; // 10ns 周期
    end
    
    // 测试序列
    initial begin
        // 初始化
        rst = 0;
        #20;
        
        // 复位释放
        rst = 1;
        #1000; // 运行足够的时间观察多个周期
        
        // 再次复位测试
        rst = 0;
        #20;
        rst = 1;
        #1000;
        
        // 结束测试
        #100;
        $finish;
    end
    
    // 监控输出
    initial begin
        $monitor("Time: %0t, clk_in: %b, rst: %b, clk_out: %b", $time, clk_in, rst, clk_out);
    end
    
    // 生成波形文件
    initial begin
        $dumpfile("tb_div_M_N.vcd");
        $dumpvars(0, tb_div_M_N);
    end
    
endmodule
