`timescale 1ns/1ps

module async_fifo_tb;

    // ---------------------------------------------------------
    // 1. Parameters & Signals
    // ---------------------------------------------------------
    localparam DSIZE = 8;
    localparam ASIZE = 4;
    localparam DEPTH = 1 << ASIZE; // 16 slots

    // DUT Signals
    logic             winc, wclk, wrst_n;
    logic             rinc, rclk, rrst_n;
    logic [DSIZE-1:0] wdata;
    wire  [DSIZE-1:0] rdata;
    wire              wfull;
    wire              rempty;

    // Scoreboard (Reference Queue) & Tracking Counters
    logic [DSIZE-1:0] ref_q [$];
    int               pass_count = 0;
    int               err_count  = 0;

    // ---------------------------------------------------------
    // 2. DUT Instantiation
    // ---------------------------------------------------------
    async_fifo #(
        .DSIZE(DSIZE),
        .ASIZE(ASIZE)
    ) dut (
        .winc   (winc),
        .wclk   (wclk),
        .wrst_n (wrst_n),
        .rinc   (rinc),
        .rclk   (rclk),
        .rrst_n (rrst_n),
        .wdata  (wdata),
        .rdata  (rdata),
        .wfull  (wfull),
        .rempty (rempty)
    );

    // ---------------------------------------------------------
    // 3. Asynchronous Clocks (Non-integer / Prime Ratio)
    // ---------------------------------------------------------
    initial wclk = 0;
    always #5.0 wclk = ~wclk;   // 100 MHz (10 ns period)

    initial rclk = 0;
    always #7.0 rclk = ~rclk;   // ~71.4 MHz (14 ns period)

    // ---------------------------------------------------------
    // 4. Waveform Dump (for GTKWave / WaveTrace in VS Code)
    // ---------------------------------------------------------
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, async_fifo_tb);
    end

    // ---------------------------------------------------------
    // 5. Scoreboard Monitors (Automatic Self-Checking)
    // ---------------------------------------------------------
    // Write monitor: Push to reference queue whenever a valid write occurs
    always @(posedge wclk) begin
        if (wrst_n && winc && !wfull) begin
            ref_q.push_back(wdata);
        end
    end

    // Read monitor: Pop from reference queue & compare against DUT rdata
    always @(posedge rclk) begin
        if (rrst_n && rinc && !rempty) begin
            if (ref_q.size() == 0) begin
                $error("[%0t] UNDERFLOW ERROR: Read attempted while scoreboard empty!", $time);
                err_count++;
            end else begin
                logic [DSIZE-1:0] expected;
                expected = ref_q.pop_front();
                if (rdata === expected) begin
                    pass_count++;
                end else begin
                    $error("[%0t] MISMATCH: Got 0x%0h, Expected 0x%0h", $time, rdata, expected);
                    err_count++;
                end
            end
        end
    end

    // ---------------------------------------------------------
    // 6. Helper Tasks
    // ---------------------------------------------------------
    task automatic apply_reset();
        winc   = 0;
        rinc   = 0;
        wdata  = 0;
        wrst_n = 0;
        rrst_n = 0;
        repeat (4) @(posedge wclk);
        repeat (4) @(posedge rclk);
        wrst_n = 1;
        rrst_n = 1;
        @(posedge wclk);
        $display("[%0t] Reset complete. wfull=%b, rempty=%b", $time, wfull, rempty);
    endtask

    task automatic write_word(input logic [DSIZE-1:0] val);
        @(negedge wclk);
        winc  = 1'b1;
        wdata = val;
        @(posedge wclk);
        #1;
        winc  = 1'b0;
    endtask

    task automatic read_word();
        @(negedge rclk);
        rinc = 1'b1;
        @(posedge rclk);
        #1;
        rinc = 1'b0;
    endtask

    // ---------------------------------------------------------
    // 7. Test Sequence
    // ---------------------------------------------------------
    initial begin
        $display("========================================");
        $display("  Starting Async FIFO Simulation");
        $display("========================================");

        apply_reset();

        // TEST 1: Fill FIFO completely & attempt 2 extra overflow writes
        $display("\n[%0t] --- TEST 1: Fill to Full + Overflow Protection ---", $time);
        for (int i = 0; i < DEPTH + 2; i++) begin
            write_word(8'hA0 + i);
            if (i == DEPTH - 1)
                $display("[%0t] Wrote %0d words. wfull=%b (expected 1)", $time, DEPTH, wfull);
        end

        // Wait a few read cycles for 2-FF synchronizer to propagate wptr -> rclk
        repeat (5) @(posedge rclk);

        // TEST 2: Drain FIFO completely & attempt 2 extra underflow reads
        $display("\n[%0t] --- TEST 2: Drain to Empty + Underflow Protection ---", $time);
        for (int i = 0; i < DEPTH + 2; i++) begin
            read_word();
            if (i == DEPTH - 1)
                $display("[%0t] Read %0d words. rempty=%b (expected 1)", $time, DEPTH, rempty);
        end

        // Wait a few write cycles for 2-FF synchronizer to propagate rptr -> wclk
        repeat (5) @(posedge wclk);

        // TEST 3: Simultaneous Randomized Read/Write Stress Test (200 cycles)
        $display("\n[%0t] --- TEST 3: Simultaneous Random Stress ---", $time);
        fork
            // Writer thread
            begin
                repeat (200) begin
                    @(negedge wclk);
                    winc  = ($urandom_range(0, 99) < 70); // 70% write probability
                    wdata = $urandom_range(0, 255);
                end
                @(negedge wclk) winc = 0;
            end
            // Reader thread
            begin
                repeat (150) begin
                    @(negedge rclk);
                    rinc = ($urandom_range(0, 99) < 60); // 60% read probability
                end
                @(negedge rclk) rinc = 0;
            end
        join

        // Drain whatever remains in the FIFO
        repeat (5) @(posedge rclk);
        while (!rempty) begin
            read_word();
        end

        // ---------------------------------------------------------
        // 8. Final Report
        // ---------------------------------------------------------
        repeat (5) @(posedge rclk);
        $display("\n========================================");
        $display("  Simulation Summary");
        $display("  Passed Transactions : %0d", pass_count);
        $display("  Errors              : %0d", err_count);
        $display("  Remaining in Ref Q  : %0d", ref_q.size());
        if (err_count == 0 && ref_q.size() == 0)
            $display("  RESULT: ALL TESTS PASSED!");
        else
            $display("  RESULT: FAILED!");
        $display("========================================");
        $finish;
    end

endmodule

