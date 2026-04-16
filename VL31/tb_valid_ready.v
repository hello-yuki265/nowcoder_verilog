`timescale 1ns/1ns

module tb_valid_ready;

    // 输入信号
    reg clk;
    reg rst_n;
    reg [7:0] data_in;
    reg valid_a;
    reg ready_b;
    
    // 输出信号
    wire ready_a;
    wire valid_b;
    wire [9:0] data_out;
    
    // 实例化被测试模块
    valid_ready uut(
        .clk(clk),
        .rst_n(rst_n),
        .data_in(data_in),
        .valid_a(valid_a),
        .ready_b(ready_b),
        .ready_a(ready_a),
        .valid_b(valid_b),
        .data_out(data_out)
    );
    
    // 时钟生成
    initial begin
        clk = 0;
        forever #5 clk = ~clk; // 100MHz时钟
    end
    
    // 测试流程 - 根据波形图设置
    initial begin
        // 初始化信号
        rst_n = 0;
        data_in = 0;
        valid_a = 0;
        ready_b = 0;
        
        // 复位
        #20;
        rst_n = 1;
        #10;
        
        // 重复测试场景多次，以观察长期稳定性
        repeat(5) begin
            // 按照波形图设置信号
            // 第一个数据: 1
            data_in = 8'h01;
            valid_a = 1;
            ready_b = 0;
            #10;
            
            // 第二个数据: 2
            data_in = 8'h02;
            #10;
            
            // 第三个数据: 3
            data_in = 8'h03;
            #10;
            
            // 第四个数据: 4
            data_in = 8'h04;
            #10;
            
            // 第五个数据: 5, 同时ready_b置1
            data_in = 8'h05;
            ready_b = 1;
            #10;
            
            // 暂停一个周期
            valid_a = 0;
            data_in = 0;
            #10;
            
            // 第六个数据: 2
            valid_a = 1;
            data_in = 8'h02;
            #10;
            
            // 暂停两个周期
            valid_a = 0;
            data_in = 0;
            #20;
        end
        
        // 结束仿真
        #100;
        $finish;
    end
    
    // 波形观察
    initial begin
        $dumpfile("tv_valid_ready.vcd");
        $dumpvars(0, tb_valid_ready);
    end
    
    // 监控输出
    always @(posedge clk) begin
        $display("Time: %0t, valid_a: %b, ready_a: %b, data_in: %h, valid_b: %b, ready_b: %b, data_out: %h", 
                 $time, valid_a, ready_a, data_in, valid_b, ready_b, data_out);
    end
    
endmodule