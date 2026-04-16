`timescale 1ns/1ns

// =============================================================================
// File Name : sva_asyn_fifo.sv
// Author    : Codex
// Purpose   : 为 asyn_fifo DUT 提供一个“外置式”的 SVA 验证文件
//
// 设计目标：
// 1. 不修改 DUT 源码，通过 bind 语法把断言模块挂接到 DUT
// 2. 既检查结构级行为（指针、Gray 码、同步器、满空公式）
//    也检查功能级行为（读写是否正确、数据顺序是否一致）
// 3. 保持 ModelSim 可编译、可仿真、可直接接入现有 tb
//
// 使用方式：
// 1. 与 asyn_fifo.v 一起编译
// 2. 若使用 ModelSim，建议使用：
//      vlog -sv -mfcu -cuname sva_bind_cu asyn_fifo.v sva_asyn_fifo.sv tb_xxx.sv
// 3. 仿真时无需在 DUT 中例化本模块，文件末尾 bind 会自动连接
//
// 文件组织说明：
// Part 1  : Checker 模块接口定义
// Part 2  : 辅助函数与静态配置检查
// Part 3  : 参考模型（software queue）与辅助计数器
// Part 4  : 按功能域分组的 SVA property
// Part 5  : assert / cover 实例化
// Part 6  : bind 框架
// =============================================================================

module asyn_fifo_sva #(
    parameter int WIDTH  = 8,
    parameter int DEPTH  = 16,
    parameter int ADDR_W = $clog2(DEPTH) + 1
) (
    // -------------------------------------------------------------------------
    // A. DUT 顶层接口信号
    // 这些信号来自 asyn_fifo 模块端口，是“黑盒视角”下就能观察到的内容。
    // -------------------------------------------------------------------------
    input  logic              wclk,
    input  logic              rclk,
    input  logic              wrstn,
    input  logic              rrstn,
    input  logic              winc,
    input  logic              rinc,
    input  logic [WIDTH-1:0]  wdata,
    input  logic              wfull,
    input  logic              rempty,
    input  logic [WIDTH-1:0]  rdata,

    // -------------------------------------------------------------------------
    // B. DUT 内部观测点
    // 这些信号并不是 DUT 端口，而是 DUT 内部寄存器 / 组合信号。
    // 通过 bind 连接后，checker 可以直接观察这些内部实现细节。
    //
    // 这样做的好处：
    // 1. 可以直接检查内部实现公式是否正确
    // 2. 可以把“功能错误”和“结构实现错误”区分开
    // 3. 审查时更容易定位问题出在指针、同步器还是满空逻辑
    // -------------------------------------------------------------------------
    input  logic [ADDR_W-1:0] wbin,
    input  logic [ADDR_W-1:0] wptr,
    input  logic [ADDR_W-1:0] wbin_next,
    input  logic [ADDR_W-1:0] wgray_next,
    input  logic [ADDR_W-1:0] rbin,
    input  logic [ADDR_W-1:0] rptr,
    input  logic [ADDR_W-1:0] rbin_next,
    input  logic [ADDR_W-1:0] rgray_next,
    input  logic [ADDR_W-1:0] rptr_sync_r,
    input  logic [ADDR_W-1:0] rptr_sync,
    input  logic [ADDR_W-1:0] wptr_sync_r,
    input  logic [ADDR_W-1:0] wptr_sync,
    input  logic              fifo_full_w_val,
    input  logic              fifo_empty_r_val,
    input  logic              wenc,
    input  logic              renc
);

    // =========================================================================
    // Part 1. 辅助函数
    // =========================================================================
    //
    // 这里放不会产生硬件状态、只用于表达式计算的辅助函数。
    // 这样写的目的，是让下面的 property 更接近“规格说明书”，
    // 而不是把很多位运算公式直接塞进断言里，影响可读性。
    // -------------------------------------------------------------------------

    // 将二进制指针编码为 Gray 指针。
    // DUT 中 wptr / rptr 就是按这个规则生成的。
    // 后续断言会反复检查：
    // - 当前 Gray 指针是否与当前 binary 指针对应
    // - 指针步进后，下一个 Gray 值是否正确
    function automatic logic [ADDR_W-1:0] gray_encode(input logic [ADDR_W-1:0] bin_val);
        gray_encode = (bin_val >> 1) ^ bin_val;
    endfunction

    // 判断 DEPTH 是否为 2 的幂。
    // 对于这种典型异步 FIFO 实现，Gray 指针跨域同步和满空判定
    // 默认建立在“深度为 2 的幂”这一前提上，因此这里做静态配置检查。
    function automatic bit is_power_of_two(input int value);
        return (value > 0) && ((value & (value - 1)) == 0);
    endfunction

    // =========================================================================
    // Part 2. 参考模型与验证辅助状态
    // =========================================================================
    //
    // 断言分两类：
    // 1. 结构类：检查 DUT 内部公式和时序实现
    // 2. 功能类：检查“写进去什么，读出来什么”
    //
    // 对于功能类检查，仅靠 DUT 内部指针还不够，需要一个黄金参考模型。
    // 这里使用 SystemVerilog queue 作为“软件参考 FIFO”：
    // - 每次合法写：push_back(wdata)
    // - 每次合法读：pop_front()，并与 DUT 的 rdata 比较
    //
    // 这部分不会综合，只用于仿真验证，非常适合做 SVA 辅助建模。
    // -------------------------------------------------------------------------

    // 软件参考 FIFO。
    // 队首元素表示“下一次合法读应该返回的数据”。
    logic [WIDTH-1:0] exp_q[$];

    // 保存一次合法读操作对应的“期望读出值”。
    // 因为 DUT 的 RAM 是在 rclk 上沿时输出 rdata，
    // 所以我们在合法读发生时把期望值先存下来，下一拍再对比。
    logic [WIDTH-1:0] exp_rdata_hold;

    // read_pending = 1 表示“上一拍发生了合法读，本拍应该检查 rdata”。
    logic             read_pending;

    // 写/读事务统计计数器。
    // 用于做一些整体性检查，例如“合法读次数不应超过合法写次数”。
    int unsigned      write_count;
    int unsigned      read_count;

    // =========================================================================
    // Part 3. 静态配置检查
    // =========================================================================
    //
    // 这部分在仿真启动时执行一次，主要用于捕获“参数配置本身就不合理”的问题。
    // 这种问题如果不提前报出，后面的断言可能会出现大量连锁误报。
    // -------------------------------------------------------------------------
    initial begin
        if (!is_power_of_two(DEPTH)) begin
            $error("[SVA][CFG] DEPTH=%0d is invalid. This DUT expects DEPTH to be a power of 2.", DEPTH);
        end

        if (DEPTH < 2) begin
            $error("[SVA][CFG] DEPTH=%0d is too small. DEPTH must be at least 2.", DEPTH);
        end
    end

    // =========================================================================
    // Part 4. 参考模型维护逻辑
    // =========================================================================
    //
    // 4.1 写域参考模型更新
    // - 只要 DUT 接受了一次合法写（wenc=1），就把 wdata 推入参考队列
    // - 任一侧复位拉低，都清空参考模型
    //
    // 为什么任一侧复位都清空？
    // - 当前 DUT 的设计在单侧复位场景下会让局部状态重新初始化
    // - 为避免复位恢复期内参考模型与 DUT 状态失配造成误报，
    //   这里采用“保守清空”策略
    // - 这更适合教学、审查和首次接入；如果后续需要精细验证单侧复位恢复，
    //   可以再把参考模型拆成更严格的版本
    // -------------------------------------------------------------------------
    always_ff @(posedge wclk or negedge wrstn or negedge rrstn) begin
        if (!wrstn || !rrstn) begin
            exp_q.delete();
            write_count <= 0;
        end else if (wenc) begin
            exp_q.push_back(wdata);
            write_count <= write_count + 1;
        end
    end

    // -------------------------------------------------------------------------
    // 4.2 读域参考模型更新
    // - 当 DUT 接受合法读（renc=1）时，从参考队列弹出队首元素
    // - 弹出前先把该值存入 exp_rdata_hold，供下一拍与 DUT.rdata 对比
    // - read_pending 用来标识“下一拍应该进行数据一致性检查”
    // -------------------------------------------------------------------------
    always_ff @(posedge rclk or negedge wrstn or negedge rrstn) begin
        if (!wrstn || !rrstn) begin
            exp_rdata_hold <= '0;
            read_pending   <= 1'b0;
            read_count     <= 0;
        end else begin
            read_pending <= 1'b0;

            if (renc) begin
                assert (exp_q.size() > 0)
                    else $error("[SVA][DATA] Legal read observed but reference queue is empty.");

                if (exp_q.size() > 0) begin
                    exp_rdata_hold <= exp_q[0];
                    void'(exp_q.pop_front());
                end

                read_pending <= 1'b1;
                read_count   <= read_count + 1;
            end
        end
    end

    // =========================================================================
    // Part 5. Property 分层定义
    // =========================================================================
    //
    // 本文件按“验证关注点”分层，而不是按代码出现顺序平铺：
    // A. 复位行为
    // B. 写侧行为
    // C. 读侧行为
    // D. 数据一致性
    //
    // 这样审查时可以从外到内、从简单到复杂逐层理解。
    // -------------------------------------------------------------------------

    // -------------------------------------------------------------------------
    // Group A. 复位行为检查
    // -------------------------------------------------------------------------
    //
    // 目的：
    // 1. 检查写侧复位是否把写指针和相关同步器清零
    // 2. 检查读侧复位是否把读指针和相关同步器清零
    // 3. 检查满/空标志在复位状态下是否落到正确初值
    //
    // 这些断言对应验证计划中的 A01 / A02 类条目。
    // -------------------------------------------------------------------------

    // 写侧复位时：
    // - wbin / wptr 应为 0
    // - wfull 应为 0
    // - 从读域同步过来的 rptr_sync_r / rptr_sync 也应清零
    property p_write_reset_state;
        @(posedge wclk)
        !wrstn |-> (wbin == '0 && wptr == '0 && wfull == 1'b0 &&
                    rptr_sync_r == '0 && rptr_sync == '0);
    endproperty

    // 读侧复位时：
    // - rbin / rptr 应为 0
    // - rempty 应为 1
    // - 从写域同步过来的 wptr_sync_r / wptr_sync 应清零
    property p_read_reset_state;
        @(posedge rclk)
        !rrstn |-> (rbin == '0 && rptr == '0 && rempty == 1'b1 &&
                    wptr_sync_r == '0 && wptr_sync == '0);
    endproperty

    // -------------------------------------------------------------------------
    // Group B. 写侧结构行为检查
    // -------------------------------------------------------------------------
    //
    // 核心问题：
    // 1. 满时是否禁止写入？
    // 2. 非满时写指针是否按预期加一？
    // 3. Gray 码生成是否正确？
    // 4. 满判定公式是否正确？
    // 5. 读指针同步到写域的两级同步器是否按拍传递？
    // -------------------------------------------------------------------------

    // 当 winc=1 且 wfull=1 时，DUT 不应接受写入。
    // 因而下一拍写二进制指针和写 Gray 指针都必须保持不变。
    property p_write_hold_when_full;
        @(posedge wclk) disable iff (!wrstn)
        (winc && wfull) |=> ($stable(wbin) && $stable(wptr));
    endproperty

    // 当 winc=1 且 wfull=0 时，表示发生一次合法写：
    // - 下一拍 wbin 应在当前值基础上 +1
    // - 下一拍 wptr 应等于“新 wbin”的 Gray 编码
    property p_write_inc_when_accept;
        @(posedge wclk) disable iff (!wrstn)
        (winc && !wfull) |=> (wbin == $past(wbin) + 1 &&
                              wptr == gray_encode($past(wbin) + 1));
    endproperty

    // 任意非复位时刻，写 Gray 指针都应该与当前写二进制指针一致。
    // 这是对“当前状态一致性”的持续检查。
    property p_write_gray_matches_binary;
        @(posedge wclk) disable iff (!wrstn)
        1'b1 |-> (wptr == gray_encode(wbin));
    endproperty

    // Gray 码的一个关键性质是：相邻合法状态之间只能翻转 1bit。
    // 当 wptr 发生变化时，用 $onehot 检查变化掩码是否仅有一位为 1。
    property p_write_gray_single_bit_change;
        @(posedge wclk) disable iff (!wrstn)
        (wptr != $past(wptr)) |-> $onehot(wptr ^ $past(wptr));
    endproperty

    // 检查内部写使能定义是否与设计意图一致。
    // 这个断言看起来简单，但很适合快速定位“门控条件写错”的 bug。
    property p_write_enable_definition;
        @(posedge wclk) disable iff (!wrstn)
        1'b1 |-> (wenc == (winc && !wfull));
    endproperty

    // 检查满判定组合公式本身是否正确。
    // 当前 DUT 的实现是：
    // 下一写 Gray 指针 == {同步过来的读指针高两位取反，其余位保持}
    // 该公式是异步 FIFO 中非常典型的 full 检测写法。
    property p_full_formula_combinational;
        @(posedge wclk) disable iff (!wrstn)
        1'b1 |-> (fifo_full_w_val ==
                  (wgray_next == {~rptr_sync[ADDR_W-1:ADDR_W-2], rptr_sync[ADDR_W-3:0]}));
    endproperty

    // 检查 wfull 寄存输出是否正确跟随上一拍的组合判定值。
    // 这个断言验证的是“组合逻辑 -> 寄存标志”的时序连接关系。
    property p_full_registered_output;
        @(posedge wclk) disable iff (!wrstn)
        1'b1 |=> (wfull == $past(fifo_full_w_val));
    endproperty

    // 检查从读域到写域的两级同步器链路：
    // - 第一级寄存器下一拍采到上一拍 rptr
    // - 第二级寄存器下一拍采到上一拍第一级
    //
    // 这是 CDC 结构检查，不是数学上的“亚稳态证明”，
    // 但能有效确保 RTL 至少实现成了标准的两级同步链。
    property p_rptr_sync_chain;
        @(posedge wclk) disable iff (!wrstn)
        1'b1 |=> (rptr_sync_r == $past(rptr) &&
                  rptr_sync   == $past(rptr_sync_r));
    endproperty

    // -------------------------------------------------------------------------
    // Group C. 读侧结构行为检查
    // -------------------------------------------------------------------------
    //
    // 这一组与写侧对称，重点检查：
    // 1. 空时是否禁止读出
    // 2. 非空时读指针是否正常步进
    // 3. 读 Gray 指针是否正确
    // 4. 空判定公式是否正确
    // 5. 写指针同步到读域的两级同步器是否正确
    // -------------------------------------------------------------------------

    // 当 rinc=1 且 rempty=1 时，不允许发生读指针前进。
    property p_read_hold_when_empty;
        @(posedge rclk) disable iff (!rrstn)
        (rinc && rempty) |=> ($stable(rbin) && $stable(rptr));
    endproperty

    // 当 rinc=1 且 rempty=0 时，表示发生一次合法读：
    // - 下一拍 rbin = 当前 rbin + 1
    // - 下一拍 rptr = 新 rbin 的 Gray 编码
    property p_read_inc_when_accept;
        @(posedge rclk) disable iff (!rrstn)
        (rinc && !rempty) |=> (rbin == $past(rbin) + 1 &&
                               rptr == gray_encode($past(rbin) + 1));
    endproperty

    // 持续检查读 Gray 指针与当前读二进制指针的一致性。
    property p_read_gray_matches_binary;
        @(posedge rclk) disable iff (!rrstn)
        1'b1 |-> (rptr == gray_encode(rbin));
    endproperty

    // Gray 读指针每次变化都应只变化 1bit。
    property p_read_gray_single_bit_change;
        @(posedge rclk) disable iff (!rrstn)
        (rptr != $past(rptr)) |-> $onehot(rptr ^ $past(rptr));
    endproperty

    // 检查读使能定义是否与规格一致。
    property p_read_enable_definition;
        @(posedge rclk) disable iff (!rrstn)
        1'b1 |-> (renc == (rinc && !rempty));
    endproperty

    // 空判定组合公式检查：
    // 下一读 Gray 指针 == 同步到读域的写 Gray 指针
    property p_empty_formula_combinational;
        @(posedge rclk) disable iff (!rrstn)
        1'b1 |-> (fifo_empty_r_val == (rgray_next == wptr_sync));
    endproperty

    // rempty 为寄存后的状态标志，应等于上一拍的空判定组合值。
    property p_empty_registered_output;
        @(posedge rclk) disable iff (!rrstn)
        1'b1 |=> (rempty == $past(fifo_empty_r_val));
    endproperty

    // 检查从写域到读域的两级同步器行为。
    property p_wptr_sync_chain;
        @(posedge rclk) disable iff (!rrstn)
        1'b1 |=> (wptr_sync_r == $past(wptr) &&
                  wptr_sync   == $past(wptr_sync_r));
    endproperty

    // -------------------------------------------------------------------------
    // Group D. 数据一致性与事务级行为检查
    // -------------------------------------------------------------------------
    //
    // 上面的结构检查只能保证“电路长得像 FIFO”。
    // 但真正的功能验证还需要回答：
    // - 写入顺序和读出顺序是否一致？
    // - 是否出现丢数、重读、乱序？
    // - rdata 是否只在合法读之后更新？
    //
    // 这里利用参考队列对 DUT 的事务级行为进行约束。
    // -------------------------------------------------------------------------

    // 当 read_pending 为 1，表示上一拍已发生合法读，
    // 此时 DUT.rdata 应与参考模型保存的期望值一致。
    property p_read_data_matches_reference;
        @(posedge rclk) disable iff (!rrstn || !wrstn)
        read_pending |-> (rdata == exp_rdata_hold);
    endproperty

    // 当本拍没有“待校验的合法读结果”时，rdata 应保持稳定。
    // 对应当前 DUT 的 RAM 接口行为：只有 renc 时才更新 rdata。
    property p_rdata_stable_without_accepted_read;
        @(posedge rclk) disable iff (!rrstn)
        (!read_pending) |-> $stable(rdata);
    endproperty

    // 合法读次数不应超过合法写次数。
    // 这是一个全局一致性下界检查，用于辅助发现严重的 underflow 类问题。
    property p_no_more_reads_than_writes;
        @(posedge rclk) disable iff (!rrstn || !wrstn)
        1'b1 |-> (read_count <= write_count);
    endproperty

    // =========================================================================
    // Part 6. Assertions 实例化
    // =========================================================================
    //
    // 说明：
    // 1. 这里把前面定义的 property 全部实例化为 assert property
    // 2. 每条断言都给出唯一编号，方便仿真日志检索与审查引用
    // 3. error 文本尽量直接指出“哪个子功能失败了”
    // -------------------------------------------------------------------------
    A01_WRITE_RESET_STATE: assert property (p_write_reset_state)
        else $error("[SVA][A01] Write-domain reset state is incorrect.");

    A02_READ_RESET_STATE: assert property (p_read_reset_state)
        else $error("[SVA][A02] Read-domain reset state is incorrect.");

    A03_WRITE_HOLD_WHEN_FULL: assert property (p_write_hold_when_full)
        else $error("[SVA][A03] Write pointer changed while FIFO was full.");

    A04_WRITE_INC_WHEN_ACCEPT: assert property (p_write_inc_when_accept)
        else $error("[SVA][A04] Write pointer did not increment correctly.");

    A05_READ_HOLD_WHEN_EMPTY: assert property (p_read_hold_when_empty)
        else $error("[SVA][A05] Read pointer changed while FIFO was empty.");

    A06_READ_INC_WHEN_ACCEPT: assert property (p_read_inc_when_accept)
        else $error("[SVA][A06] Read pointer did not increment correctly.");

    A07_WRITE_GRAY_MATCHES_BINARY: assert property (p_write_gray_matches_binary)
        else $error("[SVA][A07] Write Gray pointer does not match binary pointer.");

    A08_READ_GRAY_MATCHES_BINARY: assert property (p_read_gray_matches_binary)
        else $error("[SVA][A08] Read Gray pointer does not match binary pointer.");

    A09_WRITE_GRAY_SINGLE_BIT_CHANGE: assert property (p_write_gray_single_bit_change)
        else $error("[SVA][A09] Write Gray pointer changed by more than one bit.");

    A10_READ_GRAY_SINGLE_BIT_CHANGE: assert property (p_read_gray_single_bit_change)
        else $error("[SVA][A10] Read Gray pointer changed by more than one bit.");

    A11_FULL_FORMULA_COMBINATIONAL: assert property (p_full_formula_combinational)
        else $error("[SVA][A11] Full detection combinational formula is incorrect.");

    A12_EMPTY_FORMULA_COMBINATIONAL: assert property (p_empty_formula_combinational)
        else $error("[SVA][A12] Empty detection combinational formula is incorrect.");

    A13_RPTR_SYNC_CHAIN: assert property (p_rptr_sync_chain)
        else $error("[SVA][A13] Read pointer synchronizer chain is incorrect in write domain.");

    A14_WPTR_SYNC_CHAIN: assert property (p_wptr_sync_chain)
        else $error("[SVA][A14] Write pointer synchronizer chain is incorrect in read domain.");

    A15_FULL_REGISTERED_OUTPUT: assert property (p_full_registered_output)
        else $error("[SVA][A15] Registered full flag does not follow fifo_full_w_val.");

    A16_EMPTY_REGISTERED_OUTPUT: assert property (p_empty_registered_output)
        else $error("[SVA][A16] Registered empty flag does not follow fifo_empty_r_val.");

    A17_READ_DATA_MATCHES_REFERENCE: assert property (p_read_data_matches_reference)
        else $error("[SVA][A17] Read data does not match FIFO reference model.");

    A18_RDATA_STABLE_WITHOUT_ACCEPTED_READ: assert property (p_rdata_stable_without_accepted_read)
        else $error("[SVA][A18] rdata changed without a legal read transaction.");

    A19_NO_MORE_READS_THAN_WRITES: assert property (p_no_more_reads_than_writes)
        else $error("[SVA][A19] Accepted reads exceeded accepted writes.");

    A20_WRITE_ENABLE_DEFINITION: assert property (p_write_enable_definition)
        else $error("[SVA][A20] Internal write enable does not match specification.");

    A21_READ_ENABLE_DEFINITION: assert property (p_read_enable_definition)
        else $error("[SVA][A21] Internal read enable does not match specification.");

    // =========================================================================
    // Part 7. Cover 属性
    // =========================================================================
    //
    // 这些 cover 不是功能正确性的证明，而是“场景到达性”的记录：
    // - 某些状态/行为有没有在仿真中真的发生过？
    // - 满、空、合法读写、溢出尝试、欠读尝试是否被激活过？
    //
    // 如果你后续在 ModelSim 中打开覆盖信息，这些 cover 很适合和 testcase
    // 一起审查，确认 stimulus 是否触达了关键场景。
    // -------------------------------------------------------------------------

    // FIFO 从空状态转换到非空状态。
    C01_EMPTY_TO_NONEMPTY: cover property (@(posedge rclk) disable iff (!rrstn)
                                           $past(rempty) && !rempty);

    // FIFO 从非满状态转换到满状态。
    C02_NONFULL_TO_FULL: cover property (@(posedge wclk) disable iff (!wrstn)
                                         $past(!wfull) && wfull);

    // 记录“满时仍有写请求”的场景，即 overflow attempt。
    C03_OVERFLOW_ATTEMPT: cover property (@(posedge wclk) disable iff (!wrstn)
                                          winc && wfull);

    // 记录“空时仍有读请求”的场景，即 underflow attempt。
    C04_UNDERFLOW_ATTEMPT: cover property (@(posedge rclk) disable iff (!rrstn)
                                           rinc && rempty);

    // 记录合法写事务至少发生过。
    C05_LEGAL_WRITE: cover property (@(posedge wclk) disable iff (!wrstn)
                                     winc && !wfull);

    // 记录合法读事务至少发生过。
    C06_LEGAL_READ: cover property (@(posedge rclk) disable iff (!rrstn)
                                    rinc && !rempty);

endmodule

// =============================================================================
// Part 8. Bind 框架
// =============================================================================
//
// bind 的作用：
// - 把 asyn_fifo_sva 这个 checker “外挂”到每一个 asyn_fifo 实例上
// - 不需要修改 DUT 源码
// - 非常适合工程中做可插拔的验证
//
// 这里绑定了两类信号：
// 1. DUT 端口信号
// 2. DUT 内部寄存器 / 组合网表信号
//
// 审查建议：
// - 如果后续 DUT 内部变量重命名，这里需要同步更新
// - 若希望 checker 只绑定到某个特定实例，也可以把 bind 目标改成实例路径
// =============================================================================
bind asyn_fifo asyn_fifo_sva #(
    .WIDTH (WIDTH),
    .DEPTH (DEPTH)
) u_asyn_fifo_sva (
    .wclk           (wclk),
    .rclk           (rclk),
    .wrstn          (wrstn),
    .rrstn          (rrstn),
    .winc           (winc),
    .rinc           (rinc),
    .wdata          (wdata),
    .wfull          (wfull),
    .rempty         (rempty),
    .rdata          (rdata),
    .wbin           (wbin),
    .wptr           (wptr),
    .wbin_next      (wbin_next),
    .wgray_next     (wgray_next),
    .rbin           (rbin),
    .rptr           (rptr),
    .rbin_next      (rbin_next),
    .rgray_next     (rgray_next),
    .rptr_sync_r    (rptr_sync_r),
    .rptr_sync      (rptr_sync),
    .wptr_sync_r    (wptr_sync_r),
    .wptr_sync      (wptr_sync),
    .fifo_full_w_val(fifo_full_w_val),
    .fifo_empty_r_val(fifo_empty_r_val),
    .wenc           (wenc),
    .renc           (renc)
);
