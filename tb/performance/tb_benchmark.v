`timescale 1ns/1ps

module tb_benchmark;

    parameter BENCH = 0;

    reg clk;
    reg rst_n;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    core_harness #(.BPRED(0), .LOW_POWER(0)) h0 (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(0)) h1 (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .BP_INDEX_BITS(4)) h2 (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .BP_INDEX_BITS(4), .BP_HIST_BITS(4)) h3 (.clk(clk), .rst_n(rst_n));

    `include "check.vh"

    reg [31:0] expected [0:15];
    integer c0, c1, c2, c3;
    integer guard;
    integer k;
    reg [8*12-1:0] bname;

    task load_program;
        begin
            case (BENCH)
                0: begin bname = "arith";     $readmemh("programs/benchmarks/arith.hex", h0.imem.mem); $readmemh("programs/benchmarks/arith.hex", h1.imem.mem); $readmemh("programs/benchmarks/arith.hex", h2.imem.mem); $readmemh("programs/benchmarks/arith.hex", h3.imem.mem); end
                1: begin bname = "custom";    $readmemh("programs/benchmarks/custom.hex", h0.imem.mem); $readmemh("programs/benchmarks/custom.hex", h1.imem.mem); $readmemh("programs/benchmarks/custom.hex", h2.imem.mem); $readmemh("programs/benchmarks/custom.hex", h3.imem.mem); end
                2: begin bname = "branch";    $readmemh("programs/benchmarks/branch.hex", h0.imem.mem); $readmemh("programs/benchmarks/branch.hex", h1.imem.mem); $readmemh("programs/benchmarks/branch.hex", h2.imem.mem); $readmemh("programs/benchmarks/branch.hex", h3.imem.mem); end
                3: begin bname = "loop";      $readmemh("programs/benchmarks/loop.hex", h0.imem.mem); $readmemh("programs/benchmarks/loop.hex", h1.imem.mem); $readmemh("programs/benchmarks/loop.hex", h2.imem.mem); $readmemh("programs/benchmarks/loop.hex", h3.imem.mem); end
                4: begin bname = "loadstore"; $readmemh("programs/benchmarks/loadstore.hex", h0.imem.mem); $readmemh("programs/benchmarks/loadstore.hex", h1.imem.mem); $readmemh("programs/benchmarks/loadstore.hex", h2.imem.mem); $readmemh("programs/benchmarks/loadstore.hex", h3.imem.mem); end
                5: begin bname = "hazard";    $readmemh("programs/benchmarks/hazard.hex", h0.imem.mem); $readmemh("programs/benchmarks/hazard.hex", h1.imem.mem); $readmemh("programs/benchmarks/hazard.hex", h2.imem.mem); $readmemh("programs/benchmarks/hazard.hex", h3.imem.mem); end
                default: begin bname = "mixed"; $readmemh("programs/benchmarks/mixed.hex", h0.imem.mem); $readmemh("programs/benchmarks/mixed.hex", h1.imem.mem); $readmemh("programs/benchmarks/mixed.hex", h2.imem.mem); $readmemh("programs/benchmarks/mixed.hex", h3.imem.mem); end
            endcase
        end
    endtask

    task report;
        input [8*10-1:0] cfg;
        input [31:0] cycles;
        input [31:0] instr;
        input [31:0] stalls;
        input [31:0] flushes;
        input [31:0] branches;
        input [31:0] mispredicts;
        input [31:0] data_hazards;
        input [31:0] result;
        begin
            $display("BENCH %0s %0s cycles=%0d instr=%0d cpi_x1000=%0d stalls=%0d flushes=%0d branches=%0d mispredicts=%0d data_hazards=%0d result=%0d",
                     bname, cfg, cycles, instr, (cycles * 1000) / instr, stalls, flushes, branches, mispredicts, data_hazards, result);
            check_eq("benchmark result", result, expected[BENCH]);
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        $readmemh("programs/benchmarks/expected.hex", expected);
        rst_n = 1'b0;
        for (k = 0; k < 1024; k = k + 1) begin
            h0.imem.mem[k] = 32'h13; h1.imem.mem[k] = 32'h13; h2.imem.mem[k] = 32'h13; h3.imem.mem[k] = 32'h13;
        end
        load_program;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        c0 = 0; c1 = 0; c2 = 0; c3 = 0;
        guard = 0;
        while (!(h0.done_seen && h1.done_seen && h2.done_seen && h3.done_seen) && guard < 20000) begin
            @(negedge clk);
            guard = guard + 1;
            if (h0.done_seen && c0 == 0) c0 = h0.m_cycle;
            if (h1.done_seen && c1 == 0) c1 = h1.m_cycle;
            if (h2.done_seen && c2 == 0) c2 = h2.m_cycle;
            if (h3.done_seen && c3 == 0) c3 = h3.m_cycle;
        end
        check(guard < 20000, "benchmark finished");
        repeat (12) @(negedge clk);
        report("baseline", c0, h0.done_commit + 1, h0.dut.u_monitor.cnt_stall, h0.dut.u_monitor.cnt_flush, h0.dut.u_monitor.cnt_branch, h0.dut.u_monitor.cnt_mispredict, h0.dut.u_monitor.cnt_data_hazard, h0.dmem.mem[128]);
        report("static",   c1, h1.done_commit + 1, h1.dut.u_monitor.cnt_stall, h1.dut.u_monitor.cnt_flush, h1.dut.u_monitor.cnt_branch, h1.dut.u_monitor.cnt_mispredict, h1.dut.u_monitor.cnt_data_hazard, h1.dmem.mem[128]);
        report("bimodal",  c2, h2.done_commit + 1, h2.dut.u_monitor.cnt_stall, h2.dut.u_monitor.cnt_flush, h2.dut.u_monitor.cnt_branch, h2.dut.u_monitor.cnt_mispredict, h2.dut.u_monitor.cnt_data_hazard, h2.dmem.mem[128]);
        report("gshare",   c3, h3.done_commit + 1, h3.dut.u_monitor.cnt_stall, h3.dut.u_monitor.cnt_flush, h3.dut.u_monitor.cnt_branch, h3.dut.u_monitor.cnt_mispredict, h3.dut.u_monitor.cnt_data_hazard, h3.dmem.mem[128]);
        check_eq("same store count (static)", h1.nstore, h0.nstore);
        check_eq("same store count (bimodal)", h2.nstore, h0.nstore);
        check_eq("same store count (gshare)", h3.nstore, h0.nstore);
        for (k = 0; k < h0.nstore; k = k + 1) begin
            check_eq("store stream static", h1.store_log[k], h0.store_log[k]);
            check_eq("store stream bimodal", h2.store_log[k], h0.store_log[k]);
            check_eq("store stream gshare", h3.store_log[k], h0.store_log[k]);
        end
        check_eq("model agrees (baseline)", h0.model_errors, 0);
        check_eq("model agrees (bimodal)", h2.model_errors, 0);
        $display("[tb_benchmark %0s] checks=%0d failures=%0d", bname, checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
