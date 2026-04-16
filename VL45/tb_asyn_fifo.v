`timescale 1ns/1ns

module tb_asyn_fifo;

    localparam WIDTH      = 8;
    localparam DEPTH      = 16;
    localparam MODEL_SIZE = 256;

    reg                 wclk;
    reg                 rclk;
    reg                 wrstn;
    reg                 rrstn;
    reg                 winc;
    reg                 rinc;
    reg  [WIDTH-1:0]    wdata;
    wire                wfull;
    wire                rempty;
    wire [WIDTH-1:0]    rdata;

    reg  [WIDTH-1:0]    model_mem [0:MODEL_SIZE-1];
    integer             model_wr_ptr;
    integer             model_rd_ptr;
    integer             pass_count;
    integer             error_count;
    integer             i;
    integer             write_seed;
    integer             read_seed;
    reg  [WIDTH-1:0]    next_data;
    reg                 accepted;

    function integer occupancy;
        input integer unused;
        begin
            occupancy = model_wr_ptr - model_rd_ptr;
        end
    endfunction

    asyn_fifo #(
        .WIDTH(WIDTH),
        .DEPTH(DEPTH)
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

    initial begin
        wclk = 1'b0;
        forever #5 wclk = ~wclk;
    end

    initial begin
        rclk = 1'b0;
        forever #7 rclk = ~rclk;
    end

    task automatic note_pass;
        input [8*96-1:0] msg;
        begin
            pass_count = pass_count + 1;
            $display("[%0t] PASS : %0s", $time, msg);
        end
    endtask

    task automatic note_error;
        input [8*96-1:0] msg;
        begin
            error_count = error_count + 1;
            $display("[%0t] ERROR: %0s", $time, msg);
        end
    endtask

    task automatic expect_true;
        input condition;
        input [8*96-1:0] msg;
        begin
            if (condition) begin
                note_pass(msg);
            end else begin
                note_error(msg);
            end
        end
    endtask

    task automatic wait_wclk_cycles;
        input integer cycles;
        integer k;
        begin
            for (k = 0; k < cycles; k = k + 1) begin
                @(posedge wclk);
            end
        end
    endtask

    task automatic wait_rclk_cycles;
        input integer cycles;
        integer k;
        begin
            for (k = 0; k < cycles; k = k + 1) begin
                @(posedge rclk);
            end
        end
    endtask

    task automatic apply_reset;
        begin
            wrstn = 1'b0;
            rrstn = 1'b0;
            winc  = 1'b0;
            rinc  = 1'b0;
            wdata = {WIDTH{1'b0}};

            wait_wclk_cycles(2);
            wait_rclk_cycles(2);

            wrstn = 1'b1;
            rrstn = 1'b1;

            wait_wclk_cycles(3);
            wait_rclk_cycles(3);
        end
    endtask

    task automatic try_write;
        input  [WIDTH-1:0] data_in;
        output             write_ok;
        integer            occ_before;
        begin
            @(negedge wclk);
            occ_before = occupancy(0);
            wdata      = data_in;
            winc       = 1'b1;
            write_ok   = !wfull;

            @(posedge wclk);
            #1;

            if (write_ok) begin
                if (occ_before >= DEPTH) begin
                    note_error("write accepted when reference model is already full");
                end
                model_mem[model_wr_ptr] = data_in;
                model_wr_ptr            = model_wr_ptr + 1;
                $display("[%0t] WRITE accepted: data=0x%0h, occupancy=%0d",
                         $time, data_in, occupancy(0));
            end else begin
                $display("[%0t] WRITE blocked : data=0x%0h, occupancy=%0d",
                         $time, data_in, occ_before);
            end

            @(negedge wclk);
            winc = 1'b0;
        end
    endtask

    task automatic try_read;
        output             read_ok;
        reg    [WIDTH-1:0] expected_data;
        integer            occ_before;
        begin
            @(negedge rclk);
            occ_before = occupancy(0);
            read_ok    = !rempty;
            if (read_ok) begin
                expected_data = model_mem[model_rd_ptr];
            end
            rinc = 1'b1;

            @(posedge rclk);
            #1;

            if (read_ok) begin
                if (occ_before <= 0) begin
                    note_error("read accepted when reference model is already empty");
                end
                if (rdata !== expected_data) begin
                    error_count = error_count + 1;
                    $display("[%0t] ERROR: read mismatch, expected=0x%0h, actual=0x%0h",
                             $time, expected_data, rdata);
                end else begin
                    $display("[%0t] READ  matched : data=0x%0h, occupancy=%0d",
                             $time, rdata, occ_before - 1);
                end
                model_rd_ptr = model_rd_ptr + 1;
            end else begin
                $display("[%0t] READ  blocked : occupancy=%0d", $time, occ_before);
            end

            @(negedge rclk);
            rinc = 1'b0;
        end
    endtask

    initial begin
        pass_count   = 0;
        error_count  = 0;
        model_wr_ptr = 0;
        model_rd_ptr = 0;
        next_data    = 8'h11;
        write_seed   = 32'h1357;
        read_seed    = 32'h2468;

        $dumpfile("tb_asyn_fifo.vcd");
        $dumpvars(0, tb_asyn_fifo);

        apply_reset;

        expect_true(rempty === 1'b1, "rempty asserted after reset");
        expect_true(wfull  === 1'b0, "wfull deasserted after reset");
        expect_true(occupancy(0) == 0, "reference model empty after reset");

        $display("\n=== Phase 1: basic write and read ===");
        for (i = 0; i < 8; i = i + 1) begin
            try_write(next_data, accepted);
            if (accepted) begin
                next_data = next_data + 8'h13;
            end else begin
                note_error("basic write was blocked unexpectedly");
            end
        end

        wait_rclk_cycles(4);
        expect_true(rempty === 1'b0, "rempty cleared after write burst");

        for (i = 0; i < 8; i = i + 1) begin
            try_read(accepted);
            if (!accepted) begin
                note_error("basic read was blocked unexpectedly");
            end
        end

        wait_rclk_cycles(2);
        wait_wclk_cycles(2);
        expect_true(rempty === 1'b1, "rempty asserted after draining phase 1");
        expect_true(wfull  === 1'b0, "wfull stayed low after draining phase 1");
        expect_true(occupancy(0) == 0, "reference model empty after phase 1");

        $display("\n=== Phase 2: fill, overflow protection and drain ===");
        for (i = 0; i < DEPTH; i = i + 1) begin
            try_write(8'h80 + i[7:0], accepted);
            if (!accepted) begin
                note_error("fill phase write was blocked before FIFO became full");
            end
        end

        expect_true(occupancy(0) == DEPTH, "reference model reached full depth");
        expect_true(wfull === 1'b1, "wfull asserted when FIFO became full");

        for (i = 0; i < 3; i = i + 1) begin
            try_write(8'hf0 + i[7:0], accepted);
            if (accepted) begin
                note_error("overflow write should have been blocked");
            end
        end

        expect_true(occupancy(0) == DEPTH, "overflow attempts did not change FIFO contents");

        wait_rclk_cycles(4);
        expect_true(rempty === 1'b0, "rempty deasserted before drain from full state");

        for (i = 0; i < DEPTH; i = i + 1) begin
            try_read(accepted);
            if (!accepted) begin
                note_error("read was blocked while draining full FIFO");
            end
        end

        wait_rclk_cycles(2);
        wait_wclk_cycles(4);
        expect_true(rempty === 1'b1, "rempty asserted after draining full FIFO");
        expect_true(wfull  === 1'b0, "wfull cleared after read pointer synchronization");

        for (i = 0; i < 3; i = i + 1) begin
            try_read(accepted);
            if (accepted) begin
                note_error("underflow read should have been blocked");
            end
        end

        expect_true(occupancy(0) == 0, "reference model empty after overflow and underflow checks");

        $display("\n=== Phase 3: mixed asynchronous traffic ===");
        fork
            begin : writer_proc
                integer sent;
                integer attempts;
                reg local_ok;
                sent     = 0;
                attempts = 0;
                while ((sent < 24) && (attempts < 80)) begin
                    try_write(next_data, local_ok);
                    attempts = attempts + 1;
                    if (local_ok) begin
                        next_data = next_data + 8'h17;
                        sent      = sent + 1;
                    end
                    if (($random(write_seed) & 32'h3) == 0) begin
                        wait_wclk_cycles(1);
                    end
                end
                if (sent != 24) begin
                    note_error("writer process timed out before sending all data");
                end
            end

            begin : reader_proc
                integer received;
                integer attempts;
                reg local_ok;
                wait_rclk_cycles(5);
                received = 0;
                attempts = 0;
                while ((received < 24) && (attempts < 100)) begin
                    try_read(local_ok);
                    attempts = attempts + 1;
                    if (local_ok) begin
                        received = received + 1;
                    end
                    if (($random(read_seed) & 32'h1) == 0) begin
                        wait_rclk_cycles(1);
                    end
                end
                if (received != 24) begin
                    note_error("reader process timed out before receiving all data");
                end
            end
        join

        wait_rclk_cycles(3);
        wait_wclk_cycles(3);
        expect_true(occupancy(0) == 0, "reference model empty after mixed traffic");
        expect_true(rempty === 1'b1, "rempty asserted after mixed traffic");
        expect_true(wfull  === 1'b0, "wfull deasserted after mixed traffic");

        $display("\nSimulation finished: pass_count=%0d, error_count=%0d",
                 pass_count, error_count);

        if (error_count == 0) begin
            $display("TB RESULT: PASS");
        end else begin
            $display("TB RESULT: FAIL");
        end

        #20;
        $finish;
    end

    initial begin
        #5000;
        $display("[%0t] ERROR: simulation timeout", $time);
        $finish;
    end

endmodule
