`timescale 1ns/1ps

//------------------------------------------------------------------------------
// File name : tb_asyn_fifo.sv
// Function  : 异步 FIFO 覆盖率驱动验证 testbench
// Author    : Codex
//
// 说明：
// 1. 该 testbench 以“覆盖率驱动验证”为主线，围绕 verification plan 中的
//    reset / full / empty / overflow / underflow / wrap / async mixed traffic
//    等场景组织激励。
// 2. 采用轻量级自检框架：
//    - Driver      : task 级事务驱动
//    - Reference   : queue 参考模型
//    - Scoreboard  : 写入入队、读取比对
//    - Coverage    : 多个 covergroup 覆盖状态、边界、交叉、时钟关系、数据模式
//    - Checker     : 即时检查 + 少量 SVA 性质检查
// 3. 文件可直接作为课程/作业中的“完整程序编写框架”使用，也方便后续继续扩展。
//------------------------------------------------------------------------------

module tb_asyn_fifo;

    //==========================================================================
    // Testbench 总体说明
    //==========================================================================
    // 这份 testbench 采用“轻量级分层验证平台”的组织方式：
    //
    // 1. 接口层：定义 DUT 连接信号、时钟和复位
    // 2. 配置层：定义参数、时钟关系、随机种子、统计计数
    // 3. 参考模型层：用 queue 维护 FIFO 的期望数据序列
    // 4. 驱动层：用 task 封装单笔/突发/随机/边界事务
    // 5. 检查层：比较 DUT 输出与参考模型，做 pass/error 记录
    // 6. 覆盖率层：统计状态、事件、数据模式、时钟关系
    // 7. 断言层：检查 full/empty 时指针稳定、Gray 编码正确等局部性质
    // 8. 场景层：把上述能力串成完整 testcase
    //
    // 推荐阅读顺序：
    // 参数和信号 -> do_write/do_read -> coverage -> assertions -> 主流程
    //==========================================================================

    //--------------------------------------------------------------------------
    // 1. 参数区
    //--------------------------------------------------------------------------
    localparam int WIDTH  = 8;
    localparam int DEPTH  = 16;
    localparam int ADDR_W = $clog2(DEPTH) + 1;

    //--------------------------------------------------------------------------
    // 2. DUT 接口信号
    //--------------------------------------------------------------------------
    logic             wclk;
    logic             rclk;
    logic             wrstn;
    logic             rrstn;
    logic             winc;
    logic             rinc;
    logic [WIDTH-1:0] wdata;
    logic             wfull;
    logic             rempty;
    logic [WIDTH-1:0] rdata;

    // DUT 接口说明：
    // wclk / rclk   : 写时钟 / 读时钟，两个时钟域完全独立
    // wrstn / rrstn : 低有效异步复位，写侧和读侧独立复位
    // winc / rinc   : 写请求 / 读请求，请求是否真正生效要看 wfull/rempty
    // wdata / rdata : 写入数据 / 读出数据
    // wfull/rempty  : 满 / 空标志位，由 DUT 在各自时钟域中产生

    //--------------------------------------------------------------------------
    // 3. 时钟控制变量
    //--------------------------------------------------------------------------
    realtime wclk_period;
    realtime rclk_period;

    typedef enum int {
        CLK_WR_FAST = 0,
        CLK_RD_FAST = 1,
        CLK_NEAR_EQ = 2
    } clk_profile_e;

    clk_profile_e clk_profile;

    // 时钟 profile 的作用：
    // 不同异步时钟关系会触发不同的边界行为，因此需要显式覆盖：
    // - 写快读慢：更容易触发接近 full 的场景
    // - 读快写慢：更容易触发接近 empty 的场景
    // - 近似同频：更容易观察一般性交错读写

    //--------------------------------------------------------------------------
    // 4. 参考模型 / 统计量
    //--------------------------------------------------------------------------
    logic [WIDTH-1:0] exp_queue[$];
    logic [WIDTH-1:0] expected_data;

    int pass_count;
    int error_count;
    int write_accept_count;
    int write_block_count;
    int read_accept_count;
    int read_block_count;
    int reset_during_write_count;
    int reset_during_read_count;

    logic       write_req_seen;
    logic       write_accept_seen;
    logic       read_req_seen;
    logic       read_accept_seen;
    logic       overflow_attempt_seen;
    logic       underflow_attempt_seen;
    logic       write_wrap_seen;
    logic       read_wrap_seen;
    logic       full_assert_seen;
    logic       full_deassert_seen;
    logic       empty_assert_seen;
    logic       empty_deassert_seen;
    logic [1:0] data_pattern_seen;

    logic [ADDR_W-1:0] prev_wbin;
    logic [ADDR_W-1:0] prev_rbin;
    logic              prev_wfull;
    logic              prev_rempty;

    int unsigned write_data_counter;
    int unsigned rand_seed;

    // 参考模型与统计变量说明：
    // exp_queue 维护“按 FIFO 语义未来应该被读出的数据序列”。
    // 各类 *_count 用于统计通过次数、阻塞次数和复位场景次数。
    // 各类 *_seen 作为闭环标记，确认关键场景至少被覆盖一次。

    //--------------------------------------------------------------------------
    // 5. 覆盖率采样变量
    //--------------------------------------------------------------------------
    int cov_occupancy;
    bit cov_winc;
    bit cov_rinc;
    bit cov_wfull;
    bit cov_rempty;
    bit cov_write_accepted;
    bit cov_read_accepted;
    bit cov_overflow_attempt;
    bit cov_underflow_attempt;
    bit cov_rw_overlap;
    bit cov_write_wrap;
    bit cov_read_wrap;
    bit cov_reset_during_write;
    bit cov_reset_during_read;
    bit [1:0] cov_data_pattern;
    int cov_clk_profile;

    // cov_* 是覆盖率采样的中间变量。
    // 这样做能把覆盖率模型和 DUT 细节解耦，也更容易表达抽象事件，
    // 例如 overflow attempt / underflow attempt / rw overlap。

    //--------------------------------------------------------------------------
    // 6. DUT 实例化
    //--------------------------------------------------------------------------
    asyn_fifo #(
        .WIDTH (WIDTH),
        .DEPTH (DEPTH)
    ) uut (
        .wclk   (wclk),
        .rclk   (rclk),
        .wrstn  (wrstn),
        .rrstn  (rrstn),
        .winc   (winc),
        .rinc   (rinc),
        .wdata  (wdata),
        .wfull  (wfull),
        .rempty (rempty),
        .rdata  (rdata)
    );

    //--------------------------------------------------------------------------
    // 7. 基础工具函数
    //--------------------------------------------------------------------------
    function automatic int occupancy();
        // occupancy 不直接读取 DUT 内部指针，而是读取参考模型深度。
        // 这样能从“功能结果”的角度描述 FIFO 中理论剩余数据量。
        return exp_queue.size();
    endfunction

    function automatic bit is_pow2(input int value);
        return (value > 0) && ((value & (value - 1)) == 0);
    endfunction

    function automatic [1:0] classify_data_pattern(input logic [WIDTH-1:0] data);
        if (data == '0) begin
            return 2'd0;
        end else if (data == {WIDTH{1'b1}}) begin
            return 2'd1;
        end else if ((data == 8'hAA) || (data == 8'h55)) begin
            return 2'd2;
        end else begin
            return 2'd3;
        end
    endfunction

    function automatic string clk_profile_name(input clk_profile_e profile);
        case (profile)
            CLK_WR_FAST: return "write faster than read";
            CLK_RD_FAST: return "read faster than write";
            default    : return "near-equal clocks with phase offset";
        endcase
    endfunction

    //--------------------------------------------------------------------------
    // 8. 日志与检查工具
    //--------------------------------------------------------------------------
    task automatic note_pass(input string msg);
        // 统一 PASS 日志格式，便于后期筛选和统计
        pass_count++;
        $display("[%0t] PASS  : %s", $time, msg);
    endtask

    task automatic note_error(input string msg);
        // 统一 ERROR 日志格式，便于后期筛选和统计
        error_count++;
        $display("[%0t] ERROR : %s", $time, msg);
    endtask

    task automatic check_true(input bit cond, input string msg);
        if (cond) begin
            note_pass(msg);
        end else begin
            note_error(msg);
        end
    endtask

    task automatic wait_wclk_cycles(input int cycles);
        repeat (cycles) @(posedge wclk);
    endtask

    task automatic wait_rclk_cycles(input int cycles);
        repeat (cycles) @(posedge rclk);
    endtask

    //--------------------------------------------------------------------------
    // 9. 时钟生成
    //--------------------------------------------------------------------------
    initial begin
        wclk = 1'b0;
        forever #(wclk_period/2.0) wclk = ~wclk;
    end

    initial begin
        rclk = 1'b0;
        forever #(rclk_period/2.0) rclk = ~rclk;
    end

    task automatic set_clock_profile(input clk_profile_e profile);
        // 设置一组新的读写时钟关系，并同步更新 coverage 采样变量
        clk_profile     = profile;
        cov_clk_profile = int'(profile);

        case (profile)
            CLK_WR_FAST: begin
                wclk_period = 8.0;
                rclk_period = 14.0;
            end
            CLK_RD_FAST: begin
                wclk_period = 16.0;
                rclk_period = 10.0;
            end
            default: begin
                wclk_period = 10.0;
                rclk_period = 11.0;
            end
        endcase

        $display("[%0t] INFO  : clock profile -> %s", $time, clk_profile_name(profile));
    endtask

    //--------------------------------------------------------------------------
    // 10. 覆盖率定义
    //--------------------------------------------------------------------------
    covergroup cg_fifo_state;
        option.per_instance = 1;

        // 状态覆盖率：
        // 核心关注 occupancy 边界值，以及满空标志和请求信号的组合关系。

        cp_occupancy: coverpoint cov_occupancy {
            bins empty      = {0};
            bins one        = {1};
            bins mid[]      = {[2:DEPTH-2]};
            bins near_full  = {DEPTH-1};
            bins full       = {DEPTH};
        }

        cp_wfull: coverpoint cov_wfull {
            bins deasserted = {0};
            bins asserted   = {1};
        }

        cp_rempty: coverpoint cov_rempty {
            bins deasserted = {0};
            bins asserted   = {1};
        }

        cp_winc: coverpoint cov_winc {
            bins off = {0};
            bins on  = {1};
        }

        cp_rinc: coverpoint cov_rinc {
            bins off = {0};
            bins on  = {1};
        }

        cp_write_acc: coverpoint cov_write_accepted {
            bins blocked  = {0};
            bins accepted = {1};
        }

        cp_read_acc: coverpoint cov_read_accepted {
            bins blocked  = {0};
            bins accepted = {1};
        }

        // 不同 occupancy 下，读写请求组合是否都覆盖到
        cx_occ_write_read: cross cp_occupancy, cp_winc, cp_rinc;

        // 满时仍然写、空时仍然读，是否都被激发过
        cx_full_write_req : cross cp_wfull, cp_winc;
        cx_empty_read_req : cross cp_rempty, cp_rinc;
    endgroup

    covergroup cg_fifo_events;
        option.per_instance = 1;

        // 事件覆盖率：
        // 关注 overflow/underflow/wrap/reset during traffic 等一次性事件

        cp_overflow_attempt: coverpoint cov_overflow_attempt {
            bins no  = {0};
            bins yes = {1};
        }

        cp_underflow_attempt: coverpoint cov_underflow_attempt {
            bins no  = {0};
            bins yes = {1};
        }

        cp_rw_overlap: coverpoint cov_rw_overlap {
            bins no  = {0};
            bins yes = {1};
        }

        cp_write_wrap: coverpoint cov_write_wrap {
            bins no  = {0};
            bins yes = {1};
        }

        cp_read_wrap: coverpoint cov_read_wrap {
            bins no  = {0};
            bins yes = {1};
        }

        cp_reset_during_write: coverpoint cov_reset_during_write {
            bins no  = {0};
            bins yes = {1};
        }

        cp_reset_during_read: coverpoint cov_reset_during_read {
            bins no  = {0};
            bins yes = {1};
        }
    endgroup

    covergroup cg_data_pattern;
        option.per_instance = 1;

        // 数据模式覆盖率：
        // 用于确认边界值和典型模式没有被随机激励遗漏

        cp_data_pattern: coverpoint cov_data_pattern {
            bins all_zero = {0};
            bins all_one  = {1};
            bins toggle   = {2};
            bins random   = {3};
        }
    endgroup

    covergroup cg_clock_relation;
        option.per_instance = 1;

        // 时钟关系覆盖率：
        // 用于确认不同异步时钟 profile 的场景都实际执行过

        cp_clk_profile: coverpoint cov_clk_profile {
            bins wr_fast = {CLK_WR_FAST};
            bins rd_fast = {CLK_RD_FAST};
            bins near_eq = {CLK_NEAR_EQ};
        }
    endgroup

    cg_fifo_state     cov_state;
    cg_fifo_events    cov_event;
    cg_data_pattern   cov_data;
    cg_clock_relation cov_clock;

    //--------------------------------------------------------------------------
    // 11. 覆盖率采样
    //--------------------------------------------------------------------------
    task automatic sample_common_coverage();
        // 统一采样“系统状态类”覆盖率。
        // 一般在一次读/写事务完成后调用，此时状态最稳定、语义最清晰。
        cov_occupancy         = occupancy();
        cov_winc              = winc;
        cov_rinc              = rinc;
        cov_wfull             = wfull;
        cov_rempty            = rempty;
        cov_rw_overlap        = write_req_seen && read_req_seen;
        cov_state.sample();
        cov_event.sample();
        cov_clock.sample();

        // 下面这些变量本质上是脉冲型事件，采样后清零，避免下一轮被误重复统计。
        cov_overflow_attempt  = 1'b0;
        cov_underflow_attempt = 1'b0;
        cov_rw_overlap        = 1'b0;
        cov_write_wrap        = 1'b0;
        cov_read_wrap         = 1'b0;
        cov_reset_during_write = 1'b0;
        cov_reset_during_read  = 1'b0;
        write_req_seen        = 1'b0;
        read_req_seen         = 1'b0;
    endtask

    task automatic sample_data_coverage(input logic [WIDTH-1:0] data);
        // 数据模式覆盖率独立采样，便于把“激励数据维度”和“功能状态维度”分开管理。
        cov_data_pattern = classify_data_pattern(data);
        cov_data.sample();
        data_pattern_seen[cov_data_pattern[1:0]] = 1'b1;
    endtask

    //--------------------------------------------------------------------------
    // 12. 参考模型与事务任务
    //--------------------------------------------------------------------------
    task automatic apply_reset(input bit keep_clock_profile = 1'b1);
        // 复位任务的职责：
        // 1. 清空接口请求信号
        // 2. 清空参考模型
        // 3. 等待两个时钟域都经历足够拍数，确保跨域同步链恢复稳定
        if (!keep_clock_profile) begin
            set_clock_profile(CLK_NEAR_EQ);
        end

        wrstn = 1'b0;
        rrstn = 1'b0;
        winc  = 1'b0;
        rinc  = 1'b0;
        wdata = '0;
        exp_queue.delete();

        wait_wclk_cycles(2);
        wait_rclk_cycles(2);

        wrstn = 1'b1;
        rrstn = 1'b1;

        wait_wclk_cycles(3);
        wait_rclk_cycles(3);

        sample_common_coverage();

        check_true(rempty === 1'b1, "rempty must be 1 after reset");
        check_true(wfull  === 1'b0, "wfull must be 0 after reset");
        check_true(occupancy() == 0, "reference queue must be empty after reset");
    endtask

    task automatic do_write(input logic [WIDTH-1:0] data_in, output bit accepted);
        bit can_write;

        // 单笔写事务流程：
        // - 在写时钟负边沿准备激励
        // - 在下一拍写时钟上升沿由 DUT 采样
        // - 若写成功，则更新参考模型和覆盖率
        @(negedge wclk);
        wdata          = data_in;
        winc           = 1'b1;
        can_write      = !wfull;
        accepted       = can_write;
        write_req_seen = 1'b1;

        @(posedge wclk);
        #1ps;

        cov_write_accepted = accepted;
        sample_data_coverage(data_in);

        if (accepted) begin
            // 合法写：参考模型入队，表示该数据未来应该按 FIFO 顺序被读出
            exp_queue.push_back(data_in);
            write_accept_count++;
            write_accept_seen = 1'b1;
            sample_common_coverage();
            if (occupancy() > DEPTH) begin
                note_error("reference occupancy exceeded DEPTH");
            end
        end else begin
            // 非法写：通常说明 FIFO 已满但仍然发起了写请求
            write_block_count++;
            overflow_attempt_seen = 1'b1;
            cov_overflow_attempt  = 1'b1;
            sample_common_coverage();
        end

        @(negedge wclk);
        winc = 1'b0;

        $display("[%0t] WRITE : data=0x%0h, accepted=%0b, occ=%0d, wfull=%0b",
                 $time, data_in, accepted, occupancy(), wfull);
    endtask

    task automatic do_read(output bit accepted);
        // 单笔读事务流程与写事务对称：
        // - 在读时钟负边沿发起请求
        // - 在下一拍读时钟上升沿采样 DUT 输出
        // - 若读成功，则弹出参考模型队首并比较 rdata
        @(negedge rclk);
        rinc          = 1'b1;
        accepted      = !rempty;
        read_req_seen = 1'b1;

        @(posedge rclk);
        #1ps;

        cov_read_accepted = accepted;

        if (accepted) begin
            // 参考模型始终保存 FIFO 语义上的“最早未读数据”
            expected_data = exp_queue.pop_front();
            read_accept_count++;
            read_accept_seen = 1'b1;

            if (rdata !== expected_data) begin
                note_error($sformatf("read mismatch, expected=0x%0h actual=0x%0h",
                                     expected_data, rdata));
            end else begin
                note_pass($sformatf("read matched, data=0x%0h", rdata));
            end

            sample_common_coverage();
        end else begin
            read_block_count++;
            underflow_attempt_seen = 1'b1;
            cov_underflow_attempt  = 1'b1;
            sample_common_coverage();
        end

        @(negedge rclk);
        rinc = 1'b0;

        $display("[%0t] READ  : accepted=%0b, occ=%0d, rempty=%0b, rdata=0x%0h",
                 $time, accepted, occupancy(), rempty, rdata);
    endtask

    task automatic write_burst(input int count, input logic [WIDTH-1:0] start_data, input logic [WIDTH-1:0] step);
        bit accepted;
        logic [WIDTH-1:0] cur_data;

        // 规则突发写：
        // 用确定性递增序列构造一组更容易审查的数据流
        cur_data = start_data;
        repeat (count) begin
            do_write(cur_data, accepted);
            if (accepted) begin
                cur_data = cur_data + step;
            end
        end
    endtask

    task automatic read_burst(input int count);
        bit accepted;
        // 规则突发读：连续读出 count 笔数据
        repeat (count) begin
            do_read(accepted);
        end
    endtask

    task automatic fill_to_full();
        bit accepted;
        bit stop_fill;

        // 构造“满 FIFO”是很多边界场景的前置条件，
        // 例如 full assert、overflow protection、full deassert。
        stop_fill = 1'b0;
        while ((occupancy() < DEPTH) && !stop_fill) begin
            do_write(write_data_counter[WIDTH-1:0], accepted);
            if (accepted) begin
                write_data_counter++;
            end else begin
                note_error("write blocked too early during fill_to_full");
                stop_fill = 1'b1;
            end
        end

        wait_wclk_cycles(2);
        check_true(occupancy() == DEPTH, "FIFO should reach full state");
        check_true(wfull === 1'b1, "wfull should assert at full state");
    endtask

    task automatic drain_to_empty();
        bit accepted;
        bit stop_drain;

        // drain_to_empty 与 fill_to_full 对偶，用于稳定构造 empty 场景。
        stop_drain = 1'b0;
        while ((occupancy() > 0) && !stop_drain) begin
            do_read(accepted);
            if (!accepted) begin
                note_error("read blocked unexpectedly during drain_to_empty");
                stop_drain = 1'b1;
            end
        end

        wait_rclk_cycles(2);
        wait_wclk_cycles(3);
        check_true(occupancy() == 0, "FIFO should be drained to empty");
        check_true(rempty === 1'b1, "rempty should assert at empty state");
    endtask

    task automatic overflow_underflow_test();
        bit accepted;
        logic [WIDTH-1:0] ovfl_data;

        // 先填满再继续写，验证 overflow 防护；
        // 再读空后继续读，验证 underflow 防护。
        fill_to_full();
        repeat (3) begin
            ovfl_data = 8'hF0 + ($urandom(rand_seed) & 'hFF);
            do_write(ovfl_data, accepted);
            if (accepted) begin
                note_error("overflow write must be blocked");
            end
        end

        drain_to_empty();
        repeat (3) begin
            do_read(accepted);
            if (accepted) begin
                note_error("underflow read must be blocked");
            end
        end
    endtask

    task automatic wrap_test();
        bit accepted;
        int i;

        // 通过“写满一部分 + 读出一部分 + 再写入”触发地址回卷
        for (i = 0; i < DEPTH + 4; i++) begin
            do_write(write_data_counter[WIDTH-1:0], accepted);
            if (accepted) begin
                write_data_counter++;
            end

            if ((i % 3) == 2) begin
                do_read(accepted);
            end
        end

        while (occupancy() > 2) begin
            do_read(accepted);
        end

        wait_wclk_cycles(2);
        wait_rclk_cycles(2);
        check_true(write_wrap_seen, "write pointer wrap should be covered");
        check_true(read_wrap_seen,  "read pointer wrap should be covered");
    endtask

    task automatic mixed_random_traffic(input int write_goal, input int read_goal);
        int writes_done;
        int reads_done;

        // 并发随机流量场景：
        // 写线程和读线程独立运行，并各自带随机空拍。
        // 这是覆盖异步交错行为最重要的场景之一。
        writes_done = 0;
        reads_done  = 0;

        fork
            begin : writer_thread
                bit accepted;
                int gap;
                logic [WIDTH-1:0] rand_data;
                while (writes_done < write_goal) begin
                    gap = $urandom(rand_seed) % 3;
                    wait_wclk_cycles(gap);
                    rand_data = $urandom(rand_seed) & 'hFF;
                    do_write(rand_data, accepted);
                    if (accepted) begin
                        writes_done++;
                    end
                end
            end
            begin : reader_thread
                bit accepted;
                int gap;
                wait_rclk_cycles(3);
                while (reads_done < read_goal) begin
                    gap = $urandom(rand_seed) % 3;
                    wait_rclk_cycles(gap);
                    do_read(accepted);
                    if (accepted) begin
                        reads_done++;
                    end
                end
            end
        join

        wait_wclk_cycles(3);
        wait_rclk_cycles(3);
    endtask

    task automatic reset_during_write_test();
        bit accepted;

        // 写侧流量中复位：
        // 写侧状态被清空后，参考模型也必须同步清空，避免后续误报数据不一致。
        do_write(8'hAA, accepted);
        @(negedge wclk);
        wdata = 8'h55;
        winc  = 1'b1;
        wrstn = 1'b0;
        cov_reset_during_write = 1'b1;
        reset_during_write_count++;
        sample_common_coverage();
        @(posedge wclk);
        #1ps;
        winc  = 1'b0;
        wrstn = 1'b1;

        exp_queue.delete();
        wait_wclk_cycles(3);
        wait_rclk_cycles(2);

        check_true(wfull === 1'b0, "wfull should recover to 0 after write reset");
    endtask

    task automatic reset_during_read_test();
        bit accepted;

        // 读侧流量中复位：
        // 这是异步 FIFO 中非常典型的“先 empty，后重新感知非空”的恢复场景。
        do_write(8'h11, accepted);
        do_write(8'h22, accepted);
        wait_rclk_cycles(3);

        @(negedge rclk);
        rinc  = 1'b1;
        rrstn = 1'b0;
        cov_reset_during_read = 1'b1;
        reset_during_read_count++;
        sample_common_coverage();
        @(posedge rclk);
        #1ps;
        check_true(rempty === 1'b1, "rempty should assert while read reset is active");
        rinc  = 1'b0;
        rrstn = 1'b1;

        // 读侧复位释放后，写指针会重新同步到读时钟域。
        // 由于前面已经写入了 2 笔数据，sync 完成后 rempty 应重新拉低。
        wait_rclk_cycles(4);
        wait_wclk_cycles(2);
        check_true(rempty === 1'b0, "rempty should deassert again after write pointer re-sync");

        do_read(accepted);
        if (!accepted) begin
            note_error("read should succeed after read reset recovery");
        end
        do_read(accepted);
        if (!accepted) begin
            note_error("second read should succeed after read reset recovery");
        end

        wait_rclk_cycles(2);
        wait_wclk_cycles(2);
        check_true(occupancy() == 0, "reference queue should be empty after read reset recovery");
    endtask

    //--------------------------------------------------------------------------
    // 13. 状态监测逻辑
    //--------------------------------------------------------------------------
    always @(posedge wclk or negedge wrstn) begin
        if (!wrstn) begin
            prev_wbin  <= '0;
            prev_wfull <= 1'b0;
        end else begin
            // 低位地址从大跳回小说明写地址回卷发生
            if ((uut.wbin[ADDR_W-2:0] < prev_wbin[ADDR_W-2:0]) && (uut.wbin != prev_wbin)) begin
                cov_write_wrap <= 1'b1;
                write_wrap_seen <= 1'b1;
            end

            // 记录 wfull 的边沿事件，便于后续闭环检查
            if (!prev_wfull && wfull) begin
                full_assert_seen <= 1'b1;
            end
            if (prev_wfull && !wfull) begin
                full_deassert_seen <= 1'b1;
            end

            prev_wbin  <= uut.wbin;
            prev_wfull <= wfull;
        end
    end

    always @(posedge rclk or negedge rrstn) begin
        if (!rrstn) begin
            prev_rbin   <= '0;
            prev_rempty <= 1'b1;
        end else begin
            // 低位地址从大跳回小说明读地址回卷发生
            if ((uut.rbin[ADDR_W-2:0] < prev_rbin[ADDR_W-2:0]) && (uut.rbin != prev_rbin)) begin
                cov_read_wrap <= 1'b1;
                read_wrap_seen <= 1'b1;
            end

            // 记录 rempty 的边沿事件
            if (!prev_rempty && rempty) begin
                empty_assert_seen <= 1'b1;
            end
            if (prev_rempty && !rempty) begin
                empty_deassert_seen <= 1'b1;
            end

            prev_rbin   <= uut.rbin;
            prev_rempty <= rempty;
        end
    end

    //--------------------------------------------------------------------------
    // 14. 断言区
    //--------------------------------------------------------------------------
    initial begin
        // 参数合法性静态检查：
        // 当前 DUT 采用典型异步 FIFO 的二进制+Gray 指针方案，
        // 深度一般要求为 2 的幂。
        if (!is_pow2(DEPTH)) begin
            $error("DEPTH=%0d is not a power of 2", DEPTH);
            $finish;
        end
    end

    property p_write_pointer_stable_when_full;
        // 满时即使仍然拉高 winc，写指针也不应该再前进
        @(posedge wclk) disable iff (!wrstn)
            (winc && wfull) |=> $stable(uut.wbin) && $stable(uut.wptr);
    endproperty

    property p_read_pointer_stable_when_empty;
        // 空时即使仍然拉高 rinc，读指针也不应该再前进
        @(posedge rclk) disable iff (!rrstn)
            (rinc && rempty) |=> $stable(uut.rbin) && $stable(uut.rptr);
    endproperty

    property p_write_gray_encoding;
        // 写域 Gray 指针与二进制指针之间必须始终满足标准转换关系
        @(posedge wclk) disable iff (!wrstn)
            uut.wptr == ((uut.wbin >> 1) ^ uut.wbin);
    endproperty

    property p_read_gray_encoding;
        // 读域 Gray 指针与二进制指针之间必须始终满足标准转换关系
        @(posedge rclk) disable iff (!rrstn)
            uut.rptr == ((uut.rbin >> 1) ^ uut.rbin);
    endproperty

    a_write_pointer_stable_when_full: assert property(p_write_pointer_stable_when_full)
        else note_error("assertion fail: write pointer changed while full");

    a_read_pointer_stable_when_empty: assert property(p_read_pointer_stable_when_empty)
        else note_error("assertion fail: read pointer changed while empty");

    a_write_gray_encoding: assert property(p_write_gray_encoding)
        else note_error("assertion fail: write gray encoding mismatch");

    a_read_gray_encoding: assert property(p_read_gray_encoding)
        else note_error("assertion fail: read gray encoding mismatch");

    //--------------------------------------------------------------------------
    // 15. 测试序列主流程
    //--------------------------------------------------------------------------
    initial begin
        // 主测试流程：
        // 1. 初始化 coverage、scoreboard 和统计变量
        // 2. 按场景顺序执行验证
        // 3. 最后输出覆盖率与结果汇总
        cov_state = new();
        cov_event = new();
        cov_data  = new();
        cov_clock = new();

        pass_count               = 0;
        error_count              = 0;
        write_accept_count       = 0;
        write_block_count        = 0;
        read_accept_count        = 0;
        read_block_count         = 0;
        reset_during_write_count = 0;
        reset_during_read_count  = 0;
        write_req_seen           = 0;
        read_req_seen            = 0;
        write_accept_seen        = 0;
        read_accept_seen         = 0;
        overflow_attempt_seen    = 0;
        underflow_attempt_seen   = 0;
        write_wrap_seen          = 0;
        read_wrap_seen           = 0;
        full_assert_seen         = 0;
        full_deassert_seen       = 0;
        empty_assert_seen        = 0;
        empty_deassert_seen      = 0;
        data_pattern_seen        = '0;
        write_data_counter       = 8'h10;
        rand_seed                = 32'h20260415;
        expected_data            = '0;
        prev_wbin                = '0;
        prev_rbin                = '0;
        prev_wfull               = 1'b0;
        prev_rempty              = 1'b1;
        cov_write_accepted       = 1'b0;
        cov_read_accepted        = 1'b0;
        cov_overflow_attempt     = 1'b0;
        cov_underflow_attempt    = 1'b0;
        cov_rw_overlap           = 1'b0;
        cov_write_wrap           = 1'b0;
        cov_read_wrap            = 1'b0;
        cov_reset_during_write   = 1'b0;
        cov_reset_during_read    = 1'b0;
        cov_data_pattern         = '0;

        $dumpfile("tb_asyn_fifo.vcd");
        $dumpvars(0, tb_asyn_fifo);

        // 场景 1：默认时钟比 + 基础 reset
        // Scenario 0: 默认时钟关系下做一次基础 reset
        set_clock_profile(CLK_NEAR_EQ);
        apply_reset(1'b1);

        // 场景 2：basic write/read，覆盖 empty -> non-empty -> empty
        // Scenario 1: 基础顺序写读
        $display("\n========== Scenario 1 : basic write/read ==========");
        write_burst(8, 8'h11, 8'h13);
        wait_rclk_cycles(4);
        check_true(rempty === 1'b0, "rempty should deassert after writes");
        read_burst(8);
        wait_wclk_cycles(3);
        wait_rclk_cycles(3);
        check_true(occupancy() == 0, "occupancy should return to 0 after basic case");

        // 场景 3：full / overflow / empty / underflow
        // Scenario 2: 满/空边界与 overflow/underflow
        $display("\n========== Scenario 2 : full / empty boundary ==========");
        overflow_underflow_test();

        // 场景 4：数据模式覆盖
        $display("\n========== Scenario 3 : data pattern coverage ==========");
        // Scenario 3: 数据模式覆盖
        do_write(8'h00,  write_accept_seen);
        do_write(8'hFF,  write_accept_seen);
        do_write(8'hAA,  write_accept_seen);
        do_write(8'h55,  write_accept_seen);
        wait_rclk_cycles(3);
        read_burst(4);

        // 场景 5：写快读慢
        $display("\n========== Scenario 4 : async mixed traffic (write fast) ==========");
        // Scenario 4: 写快读慢的异步随机流量
        set_clock_profile(CLK_WR_FAST);
        apply_reset(1'b1);
        mixed_random_traffic(20, 20);
        drain_to_empty();

        // 场景 6：读快写慢
        $display("\n========== Scenario 5 : async mixed traffic (read fast) ==========");
        // Scenario 5: 读快写慢的异步随机流量
        set_clock_profile(CLK_RD_FAST);
        apply_reset(1'b1);
        mixed_random_traffic(18, 18);
        drain_to_empty();

        // 场景 7：wrap 覆盖
        // Scenario 6: 指针回卷覆盖
        $display("\n========== Scenario 6 : pointer wrap ==========");
        set_clock_profile(CLK_NEAR_EQ);
        apply_reset(1'b1);
        wrap_test();
        drain_to_empty();

        // 场景 8：流量中复位
        // Scenario 7: 传输过程中的局部复位恢复
        $display("\n========== Scenario 7 : reset during traffic ==========");
        apply_reset(1'b1);
        reset_during_write_test();
        apply_reset(1'b1);
        reset_during_read_test();

        // 结束一致性检查
        // Final checks: 让跨域同步链稳定后，再做最终一致性检查
        wait_wclk_cycles(5);
        wait_rclk_cycles(5);
        check_true(occupancy() == 0, "reference queue should be empty at end of test");

        check_true(write_accept_count > 0, "at least one legal write should occur");
        check_true(read_accept_count  > 0, "at least one legal read should occur");
        check_true(overflow_attempt_seen, "overflow attempt should be covered");
        check_true(underflow_attempt_seen, "underflow attempt should be covered");
        check_true(full_assert_seen, "wfull assert event should be covered");
        check_true(full_deassert_seen, "wfull deassert event should be covered");
        check_true(empty_assert_seen, "rempty assert event should be covered");
        check_true(empty_deassert_seen, "rempty deassert event should be covered");
        check_true(write_wrap_seen, "write pointer wrap should be covered");
        check_true(read_wrap_seen, "read pointer wrap should be covered");
        check_true(&data_pattern_seen, "00/FF/AA55/random data patterns should be covered");

        $display("\n========== Coverage Summary ==========");
        $display("State coverage    : %0.2f%%", cov_state.get_coverage());
        $display("Event coverage    : %0.2f%%", cov_event.get_coverage());
        $display("Data coverage     : %0.2f%%", cov_data.get_coverage());
        $display("Clock coverage    : %0.2f%%", cov_clock.get_coverage());

        $display("\n========== Scoreboard Summary ==========");
        $display("write_accept_count       = %0d", write_accept_count);
        $display("write_block_count        = %0d", write_block_count);
        $display("read_accept_count        = %0d", read_accept_count);
        $display("read_block_count         = %0d", read_block_count);
        $display("reset_during_write_count = %0d", reset_during_write_count);
        $display("reset_during_read_count  = %0d", reset_during_read_count);
        $display("pass_count               = %0d", pass_count);
        $display("error_count              = %0d", error_count);

        if (error_count == 0) begin
            $display("\nTB RESULT: PASS");
        end else begin
            $display("\nTB RESULT: FAIL");
        end

        #50;
        $finish;
    end

    //--------------------------------------------------------------------------
    // 16. 超时保护
    //--------------------------------------------------------------------------
    initial begin
        // 超时保护：
        // 如果 testbench 因某个等待条件永远无法满足而卡死，仿真会在这里被终止。
        #200000;
        note_error("simulation timeout");
        $finish;
    end

endmodule
