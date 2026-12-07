`timescale 1ns/1ps

module tb_monitor_example;

    reg clk;
    reg rst_n;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    core_harness #(.BPRED(1), .BP_INDEX_BITS(4)) h (.clk(clk), .rst_n(rst_n));

    `include "check.vh"

    integer k;
    integer guard;

    initial begin
        $dumpfile("sim/tb_monitor_example.vcd");
        $dumpvars(0, h.dut.u_monitor);
        checks = 0;
        failures = 0;
        rst_n = 1'b0;
        for (k = 0; k < 1024; k = k + 1) h.imem.mem[k] = 32'h13;
        $readmemh("programs/assembly/monitor_example.hex", h.imem.mem);
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        guard = 0;
        while (!h.done_seen && guard < 1000) begin
            @(negedge clk);
            guard = guard + 1;
        end
        repeat (8) @(negedge clk);
        check(guard < 1000, "program finished");
        check_eq("minstret: 1 + 1 + 10*2 older instructions", h.dut.u_regfile.regs[10], 22);
        check_eq("branches", h.dut.u_regfile.regs[11], 10);
        check_eq("mispredictions: first taken, last not taken", h.dut.u_regfile.regs[12], 2);

        check_eq("stall cycles from CSR serialisation", h.dut.u_regfile.regs[13], 6);
        check_eq("predictor configuration", h.dut.u_regfile.regs[14], 32'h0001_0004);
        check_eq("power status", h.dut.u_regfile.regs[15], 7);
        check_eq("fault status", h.dut.u_regfile.regs[16], 0);
        check_eq("pipeline flushes: the same two mispredictions", h.dut.u_regfile.regs[17], 2);
        $display("[tb_monitor_example] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
