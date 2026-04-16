`timescale 1ns/1ns

module tb_width_24to128;

    // 输入信号
    reg clk;
    reg rst_n;
    reg valid_in;
    reg [23:0] data_in;
    
    // 输出信号
    wire valid_out;
    wire [127:0] data_out;
    
    // 实例化被测试模块
    width_24to128 uut(
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(valid_in),
        .data_in(data_in),
        .valid_out(valid_out),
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
        valid_in = 0;
        data_in = 0;
        
        // 复位
        #20;
        rst_n = 1;
        #10;
        
        // 延长测试周期，观察长期数据
        // 第一组数据
        valid_in = 1;
        data_in = 24'ha0a1a2;
        #10;
        data_in = 24'hb2b1b0;
        #10;
        data_in = 24'hc2c1c0;
        #10;
        data_in = 24'hd2d1d0;
        #10;
        data_in = 24'he2e1e0;
        #10;
        
        // 暂停一个周期
        valid_in = 0;
        data_in = 0;
        #10;
        
        // 第二组数据
        valid_in = 1;
        data_in = 24'hf2f1f0;
        #10;
        data_in = 24'h121110;
        #10;
        data_in = 24'h222120;
        #10;
        data_in = 24'h323130;
        #10;
        data_in = 24'h424140;
        #10;
        
        // 暂停一个周期
        valid_in = 0;
        data_in = 0;
        #10;
        
        // 第三组数据
        valid_in = 1;
        data_in = 24'h525150;
        #10;
        data_in = 24'h626160;
        #10;
        data_in = 24'h727170;
        #10;
        data_in = 24'h828180;
        #10;
        data_in = 24'h929190;
        #10;
        
        // 暂停一个周期
        valid_in = 0;
        data_in = 0;
        #10;
        
        // 第四组数据
        valid_in = 1;
        data_in = 24'ha2a1a0;
        #10;
        data_in = 24'hb2b1b0;
        #10;
        data_in = 24'hc2c1c0;
        #10;
        data_in = 24'hd2d1d0;
        #10;
        data_in = 24'he2e1e0;
        #10;
        
        // 结束输入
        valid_in = 0;
        data_in = 0;
        #50;
        
        // 结束仿真
        #100;
        $finish;
    end
    
    // 波形观察
    initial begin
        $dumpfile("tb_width_24to128.vcd");
        $dumpvars(0, tb_width_24to128);
    end
    
    // 监控输出
    always @(posedge clk) begin
        $display("Time: %0t, valid_in: %b, data_in: %h, valid_out: %b, data_out: %h", 
                 $time, valid_in, data_in, valid_out, data_out);
    end
    
endmodule