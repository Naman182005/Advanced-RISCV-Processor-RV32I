`timescale 1ns/1ps

module tb_power_modes;

    reg clk;
    reg rst_n;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    core_harness #(.BPRED(1)) a (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1)) b (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .LOW_POWER(0)) c (.clk(clk), .rst_n(rst_n));

    `include "check.vh"

    integer k;
    integer guard;
    integer edges_a, edges_b, edges_c;
    integer tog_a, tog_b, tog_c;
    reg [31:0] prev_a, prev_b, prev_c;

    function integer ones;
        input [31:0] x;
        integer j;
        begin
            ones = 0;
            for (j = 0; j < 32; j = j + 1) if (x[j]) ones = ones + 1;
        end
    endfunction

    always @(posedge a.dut.clk_id_ex_data) edges_a = edges_a + 1;
    always @(posedge b.dut.clk_id_ex_data) edges_b = edges_b + 1;
    always @(posedge c.dut.clk_id_ex_data) edges_c = edges_c + 1;

    always @(negedge clk) begin
        tog_a = tog_a + ones(prev_a ^ a.dut.custom_a_iso);
        tog_b = tog_b + ones(prev_b ^ b.dut.custom_a_iso);
        tog_c = tog_c + ones(prev_c ^ c.dut.custom_a_iso);
        prev_a = a.dut.custom_a_iso;
        prev_b = b.dut.custom_a_iso;
        prev_c = c.dut.custom_a_iso;
    end

    initial begin
        checks = 0;
        failures = 0;
        edges_a = 0; edges_b = 0; edges_c = 0; tog_a = 0; tog_b = 0; tog_c = 0;
        rst_n = 1'b0;
        for (k = 0; k < 1024; k = k + 1) begin
            a.imem.mem[k] = 32'h13; b.imem.mem[k] = 32'h13; c.imem.mem[k] = 32'h13;
        end
        $readmemh("programs/benchmarks/mixed.hex", a.imem.mem);
        $readmemh("programs/benchmarks/mixed.hex", b.imem.mem);
        $readmemh("programs/benchmarks/mixed.hex", c.imem.mem);
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        while (a.dut.rst_sync_n !== 1'b1 || b.dut.rst_sync_n !== 1'b1) @(negedge clk);
        check_eq("defaults: isolation and bubble gating on", a.dut.u_csr.hwctl[2:1], 3);
        b.dut.u_csr.hwctl = 3'b001;
        guard = 0;
        while (!(a.done_seen && b.done_seen && c.done_seen) && guard < 5000) begin
            @(negedge clk);
            guard = guard + 1;
        end
        repeat (12) @(negedge clk);
        check(guard < 5000, "finished");
        check_eq("same commits a/b", a.done_commit, b.done_commit);
        check_eq("same commits a/c", a.done_commit, c.done_commit);
        for (k = 0; k < a.done_commit; k = k + 1) begin
            check_eq("commit stream a/b", a.commit_log[k], b.commit_log[k]);
            check_eq("commit stream a/c", a.commit_log[k], c.commit_log[k]);
        end
        check_eq("same cycle count a/b", a.m_cycle, b.m_cycle);
        check_eq("same result", a.dmem.mem[128], 464);
        check_eq("same result (b)", b.dmem.mem[128], 464);
        check(edges_a <= edges_b, "bubble gating never adds ID/EX clock edges");
        check(edges_a < edges_b, "bubble gating removes ID/EX clock edges on this program");
        check(tog_a < tog_b, "run-time isolation removes operand toggles on this program");
        check(tog_b <= tog_c, "LOW_POWER build never adds operand toggles over baseline");
        $display("ACTIVITY id_ex data clock edges: baseline=%0d low_power_base_mode=%0d low_power_full=%0d", edges_c, edges_b, edges_a);
        $display("ACTIVITY custom unit operand toggles: baseline=%0d isolation_off=%0d isolation_on=%0d", tog_c, tog_b, tog_a);
        $display("[tb_power_modes] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
