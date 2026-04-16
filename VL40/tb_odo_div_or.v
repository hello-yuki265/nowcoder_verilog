`timescale 1ns/1ns

module tb_odo_div_or;

    // 输入信号
    reg rst;
    reg clk_in;
    
    // 输出信号
    wire clk_out7;
    
    // 实例化被测试模块
    odo_div_or uut (
        .rst(rst),
        .clk_in(clk_in),
        .clk_out7(clk_out7)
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
        #200; // 运行足够的时间观察多个周期
        
        // 再次复位测试
        rst = 0;
        #20;
        rst = 1;
        #200;
        
        // 结束测试
        #100;
        $finish;
    end
    
    // 监控输出
    initial begin
        $monitor("Time: %0t, clk_in: %b, rst: %b, clk_out7: %b", $time, clk_in, rst, clk_out7);
    end
    
    // 生成波形文件
    initial begin
        $dumpfile("tb_odo_div_or.vcd");
        $dumpvars(0, tb_odo_div_or);
    end
    
endmodule
