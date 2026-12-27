`timescale 1ns/1ps
// Self-checking testbench: functional checks, then an exhaustive single-fault
// campaign over every cell and every ordered cell pair.
module tb_mbist;
    parameter AW = 3, DW = 4, NUM_BG = 3;
    localparam DEPTH = 1 << AW;
    localparam CELLS = DEPTH * DW;

    reg clk = 0, rst_n = 0, start = 0;
    always #5 clk = ~clk;

    reg           f_en = 0, f_we = 0;
    reg  [AW-1:0] f_addr = 0;
    reg  [DW-1:0] f_wdata = 0;
    wire [DW-1:0] f_rdata, m_wdata, m_rdata, fail_bits;
    wire [AW-1:0] m_addr, fail_addr;
    wire [2:0]    fail_elem;
    wire          busy, done, fail, m_en, m_we;

    reg [3:0]    ftype = 0;
    reg          p0 = 0, p1 = 0;
    reg [AW-1:0] v_addr = 0, a_addr = 0;
    reg [31:0]   v_bit = 0, a_bit = 0;

    mbist_wrapper #(.AW(AW), .DW(DW), .NUM_BG(NUM_BG)) dut (
        .clk(clk), .rst_n(rst_n), .f_en(f_en), .f_we(f_we), .f_addr(f_addr),
        .f_wdata(f_wdata), .f_rdata(f_rdata), .bist_start(start),
        .bist_busy(busy), .bist_done(done), .bist_fail(fail),
        .bist_fail_addr(fail_addr), .bist_fail_bits(fail_bits),
        .bist_fail_elem(fail_elem), .m_en(m_en), .m_we(m_we), .m_addr(m_addr),
        .m_wdata(m_wdata), .m_rdata(m_rdata));

    sram_fault_model #(.AW(AW), .DW(DW)) mem (
        .clk(clk), .en(m_en), .we(m_we), .addr(m_addr), .wdata(m_wdata),
        .rdata(m_rdata), .ftype(ftype), .p0(p0), .p1(p1), .v_addr(v_addr),
        .a_addr(a_addr), .v_bit(v_bit), .a_bit(a_bit));

    integer errors = 0, cycles = 0, n = 0, det = 0, v, a, q, wrong = 0;
    integer tot_n = 0, tot_det = 0;

    task check(input ok, input [8*40-1:0] msg);
        if (ok) $display("PASS  %0s", msg);
        else begin errors = errors + 1; $display("FAIL  %0s", msg); end
    endtask

    // Runs one test. With drop = 1 it stops at the first miscompare.
    task run_bist(input drop);
        begin
            @(negedge clk) rst_n = 0;
            @(negedge clk) rst_n = 1; start = 1;
            @(negedge clk) start = 0;
            cycles = 1;
            while (!done && !(drop && fail)) begin
                @(negedge clk) cycles = cycles + 1;
            end
        end
    endtask

    task inject(input integer t, input integer vc, input integer ac, input integer pol);
        begin
            ftype  = t[3:0];
            v_addr = vc / DW;  v_bit = vc % DW;
            a_addr = ac / DW;  a_bit = ac % DW;
            p0 = pol[0];       p1 = pol[1];
            run_bist(1'b1);
            n = n + 1;
            if (fail) det = det + 1;
            ftype = 0;
        end
    endtask

    task report(input [8*32-1:0] name);
        begin
            $display("%0s | %0d | %0d | %0d.%0d%%", name, n, det,
                     (det*100)/n, ((det*1000)/n) % 10);
            tot_n = tot_n + n; tot_det = tot_det + det;
            n = 0; det = 0;
        end
    endtask

    initial begin
        $display("Memory %0d x %0d, %0d data backgrounds", DEPTH, DW, NUM_BG);

        // ---- Functional checks -----------------------------------------
        run_bist(1'b0);
        check(done && !fail && !busy, "fault-free memory passes");
        check(cycles == 10*DEPTH*NUM_BG + 2, "test length is 10N per background");
        $display("      test length = %0d clocks", cycles);

        @(negedge clk) f_en = 1; f_we = 1; f_addr = 5; f_wdata = 4'hA;
        @(negedge clk) f_we = 0;
        @(negedge clk) f_en = 0;
        check(f_rdata == 4'hA, "functional port works after the test");

        ftype = 1; p0 = 1; v_addr = 6; v_bit = 2;
        run_bist(1'b0);
        check(fail && fail_addr == 6 && fail_bits == (1 << 2) && fail_elem == 1,
              "stuck-at-1 located at address 6 bit 2");
        ftype = 0;
        @(negedge clk) start = 1;
        @(negedge clk) start = 0;
        check(!fail && busy, "restart clears the previous failure");
        while (!done) @(negedge clk);
        check(!fail, "repaired memory passes on restart");

        for (v = 0; v < CELLS; v = v + 1) begin
            ftype = 1; p0 = v[0]; v_addr = v / DW; v_bit = v % DW;
            run_bist(1'b1);
            if (!fail || fail_addr != v_addr || fail_bits != (1 << v_bit))
                wrong = wrong + 1;
        end
        ftype = 0;
        check(wrong == 0, "every stuck-at cell is located exactly");

        // ---- Fault campaign --------------------------------------------
        $display("fault class | injected | detected | coverage");
        for (v = 0; v < CELLS; v = v + 1)
            for (q = 0; q < 2; q = q + 1) inject(1, v, 0, q);
        report("Stuck-at");
        check(tot_det == tot_n, "stuck-at coverage is 100%");
        for (v = 0; v < CELLS; v = v + 1)
            for (q = 0; q < 2; q = q + 1) inject(2, v, 0, q);
        report("Transition");
        for (v = 0; v < DEPTH; v = v + 1)
            for (a = 0; a < DEPTH; a = a + 1)
                if (a != v) inject(6, v*DW, a*DW, 0);
        report("Address decoder");
        for (v = 0; v < CELLS; v = v + 1)
            for (a = 0; a < CELLS; a = a + 1)
                if (a != v) for (q = 0; q < 2; q = q + 1) inject(3, v, a, q);
        report("Inversion coupling");
        for (v = 0; v < CELLS; v = v + 1)
            for (a = 0; a < CELLS; a = a + 1)
                if (a != v) for (q = 0; q < 4; q = q + 1) inject(4, v, a, q);
        report("Idempotent coupling");
        for (v = 0; v < CELLS; v = v + 1)
            for (a = 0; a < CELLS; a = a + 1)
                if (a != v) for (q = 0; q < 4; q = q + 1) inject(5, v, a, q);
        report("State coupling");
        $display("TOTAL | %0d | %0d", tot_n, tot_det);
        for (v = 0; v < CELLS; v = v + 1) inject(7, v, 0, 0);
        report("Stuck-open (untargeted)");

        if (errors == 0) $display("ALL CHECKS PASSED");
        else             $display("%0d CHECKS FAILED", errors);
        $finish;
    end
endmodule
