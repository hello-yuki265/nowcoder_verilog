`timescale 1ns/1ns

module tb_sequence_test1;
    // 输入信号
    reg clk;
    reg rst;
    reg data;
    
    // 输出信号
    wire flag;
    
    // 实例化被测试模块
    sequence_test1 uut (
        .clk(clk),
        .rst(rst),
        .data(data),
        .flag(flag)
    );
    
    // 时钟生成
    initial begin
        clk = 0;
        forever #10 clk = ~clk; // 50MHz 时钟
    end
    
    // 测试序列
    initial begin
        // 初始化
        rst = 0;
        data = 0;
        #20;
        
        // 复位释放
        rst = 1;
        #20;
        
        // 测试序列 1: 正常的 10111
        $display("=== Test 1: Normal sequence 10111 ===");
        data = 1; #20; // s0
        data = 0; #20; // s1
        data = 1; #20; // s2
        data = 1; #20; // s3
        data = 1; #20; // s4 - 应该输出 flag=1
        data = 0; #20; // 下一个周期
        
        // 测试序列 2: 重叠的 101110111
        $display("=== Test 2: Overlapping sequence 101110111 ===");
        data = 1; #20; // s0
        data = 0; #20; // s1
        data = 1; #20; // s2
        data = 1; #20; // s3
        data = 1; #20; // s4 - 应该输出 flag=1
        data = 0; #20; // 新的开始
        data = 1; #20;
        data = 1; #20;
        data = 1; #20; // 这里不应该输出 flag
        
        // 测试序列 3: 不完整的序列
        $display("=== Test 3: Incomplete sequence ===");
        data = 1; #20;
        data = 0; #20;
        data = 1; #20;
        data = 0; #20; // 中途出错
        data = 1; #20;
        data = 1; #20;
        data = 1; #20; // 这里不应该输出 flag
        
        // 测试序列 4: 连续的 10111
        $display("=== Test 4: Consecutive sequence 10111 10111 ===");
        data = 1; #20;
        data = 0; #20;
        data = 1; #20;
        data = 1; #20;
        data = 1; #20; // 应该输出 flag=1
        data = 1; #20; // 新的 10111 开始
        data = 0; #20;
        data = 1; #20;
        data = 1; #20;
        data = 1; #20; // 应该输出 flag=1
        
        // 结束测试
        #100;
        $finish;
    end
    
    // 监控输出
    initial begin
        $monitor("Time: %0t, clk: %b, rst: %b, data: %b, flag: %b", $time, clk, rst, data, flag);
    end
    
    // 生成波形文件
    initial begin
        $dumpfile("tb_sequence_test1.vcd");
        $dumpvars(0, tb_sequence_test1);
    end
    
endmodule
