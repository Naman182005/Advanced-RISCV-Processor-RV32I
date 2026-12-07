`timescale 1ns/1ps

module tb_fault_injection;

    reg clk;
    reg rst_n;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    core_harness #(.BPRED(1)) h (.clk(clk), .rst_n(rst_n));

    `include "check.vh"
    `include "asm.vh"

    integer n;
    integer k;
    integer guard;
    reg [31:0] snap_cycle;

    task emit;
        input [31:0] w;
        begin
            h.imem.mem[n] = w;
            n = n + 1;
        end
    endtask

    task start;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            for (k = 0; k < 1024; k = k + 1) begin
                h.imem.mem[k] = 32'h00000013;
                h.dmem.mem[k] = 0;
            end
            for (k = 1; k < 32; k = k + 1)
                h.dut.u_regfile.regs[k] = 0;
            n = 0;
        end
    endtask

    task go;
        begin
            emit(a_sw(5'd0, 5'd0, 32'd1020));
            h.clear_logs;
            repeat (2) @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    task wait_done;
        begin
            guard = 0;
            while (!h.done_seen && guard < 500) begin
                @(negedge clk);
                guard = guard + 1;
            end
            repeat (8) @(negedge clk);
        end
    endtask

    task flip_and_wait;
        begin
            while (h.ncommit < 2) @(negedge clk);
            h.dut.u_regfile.regs[1] = h.dut.u_regfile.regs[1] ^ 32'h8;
            wait_done;
        end
    endtask

    integer t;
    initial begin
        checks = 0;
        failures = 0;
        rst_n = 1'b0;

        start;
        for (t = 0; t < 10; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        emit(a_csr(12'hB02, 5'd0, 3'b010, 5'd1));
        emit(a_csr(12'hB00, 5'd0, 3'b010, 5'd2));
        emit(a_csr(12'hB00, 5'd0, 3'b010, 5'd3));
        emit(a_csr(12'hB82, 5'd0, 3'b010, 5'd4));
        emit(a_csr(12'hC02, 5'd0, 3'b010, 5'd5));
        emit(a_addi(5'd6, 5'd0, 1));
        emit(a_csr(12'hB06, 5'd0, 3'b010, 5'd7));
        go;
        wait_done;
        check_eq("minstret counts older instructions", h.dut.u_regfile.regs[1], 10);
        check(h.dut.u_regfile.regs[3] > h.dut.u_regfile.regs[2], "mcycle advances");
        check_eq("minstreth", h.dut.u_regfile.regs[4], 0);
        check_eq("instret alias", h.dut.u_regfile.regs[5], 11 + 1 + 1 + 1);
        check_eq("no instruction was illegal", h.m_exceptions, 0);

        start;
        emit(a_csr(12'h320, 5'd4, 3'b110, 5'd0));
        for (t = 0; t < 8; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        emit(a_csr(12'hB02, 5'd0, 3'b010, 5'd1));
        emit(a_csr(12'h320, 5'd4, 3'b111, 5'd0));
        emit(a_addi(5'd0, 5'd0, 0));
        emit(a_csr(12'hB02, 5'd0, 3'b010, 5'd2));
        go;
        wait_done;
        check_eq("inhibited minstret stays at zero", h.dut.u_regfile.regs[1], 0);
        check(h.dut.u_regfile.regs[2] > 0, "released minstret counts again");

        start;
        for (t = 0; t < 6; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        emit(a_csr(12'h7C0, 5'd8, 3'b110, 5'd0));
        emit(a_csr(12'hB02, 5'd0, 3'b010, 5'd1));
        go;
        wait_done;
        check(h.dut.u_regfile.regs[1] <= 2, "clear strobe resets minstret");

        start;
        emit(a_csr(12'hFC0, 5'd1, 3'b001, 5'd1));
        emit(a_csr(12'h123, 5'd0, 3'b010, 5'd2));
        emit(a_addi(5'd3, 5'd0, 7));
        go;
        wait_done;
        check_eq("illegal CSR accesses are counted", h.m_exceptions, 2);
        check_eq("illegal CSR write has no effect", h.dut.u_regfile.regs[1], 0);
        check_eq("following instruction runs", h.dut.u_regfile.regs[3], 7);
        check_eq("exception counter", h.dut.u_monitor.cnt_exception, 2);

        start;
        emit(a_addi(5'd1, 5'd0, 5));
        for (t = 0; t < 6; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        emit(a_add(5'd2, 5'd1, 5'd1));
        for (t = 0; t < 4; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        emit(a_csr(12'h7C2, 5'd0, 3'b010, 5'd3));
        emit(a_csr(12'h7C3, 5'd0, 3'b010, 5'd4));
        emit(a_csr(12'h7C2, 5'd1, 3'b101, 5'd0));
        emit(a_csr(12'h7C2, 5'd0, 3'b010, 5'd5));
        go;
        flip_and_wait;
        check_eq("fault status bit 0", h.dut.u_regfile.regs[3], 1);
        check_eq("fault pc is the faulting instruction", h.dut.u_regfile.regs[4], 28);
        check_eq("operation used the corrupted value (not corrected)", h.dut.u_regfile.regs[2], 26);
        check_eq("write-one-to-clear", h.dut.u_regfile.regs[5], 0);
        check_eq("fault event counter", h.dut.u_monitor.cnt_fault, 1);
        check(!h.fault_halted, "report mode keeps running");

        for (t = 0; t < 32; t = t + 1) begin
            start;
            emit(a_addi(5'd1, 5'd0, 5));
            for (k = 0; k < 6; k = k + 1) emit(a_addi(5'd0, 5'd0, 0));
            emit(a_add(5'd2, 5'd1, 5'd0));
            go;
            while (h.ncommit < 2) @(negedge clk);
            h.dut.u_regfile.regs[1] = h.dut.u_regfile.regs[1] ^ (32'd1 << t);
            wait_done;
            check_eq("detected, bit position", h.dut.u_fault.status[0], 1);
            check_eq("one event", h.dut.u_monitor.cnt_fault, 1);
        end

        start;
        emit(a_addi(5'd1, 5'd0, 5));
        for (t = 0; t < 8; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        go;
        while (h.ncommit < 2) @(negedge clk);
        h.dut.u_regfile.regs[1] = h.dut.u_regfile.regs[1] ^ 32'h10;
        wait_done;
        check_eq("unread corrupted register: no report", h.dut.u_fault.status, 0);

        start;
        emit(a_csr(12'h7C1, 5'd8, 3'b110, 5'd0));
        emit(a_addi(5'd1, 5'd0, 5));
        emit(a_addi(5'd9, 5'd0, 9));
        for (t = 0; t < 5; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        emit(a_sw(5'd1, 5'd0, 32'd64));
        emit(a_add(5'd2, 5'd1, 5'd1));
        emit(a_addi(5'd7, 5'd0, 77));
        for (t = 0; t < 4; t = t + 1) emit(a_addi(5'd0, 5'd0, 0));
        go;
        while (h.ncommit < 3) @(negedge clk);
        h.dut.u_regfile.regs[1] = h.dut.u_regfile.regs[1] ^ 32'h8;
        repeat (60) @(negedge clk);
        check(h.fault_halted, "core halted");
        check_eq("faulting store did not reach memory", h.dmem.mem[16], 0);
        check_eq("faulting instruction did not write", h.dut.u_regfile.regs[2], 0);
        check_eq("younger instruction discarded", h.dut.u_regfile.regs[7], 0);
        check_eq("older instruction completed", h.dut.u_regfile.regs[9], 9);

        check_eq("faulting instruction did not retire", h.ncommit, 8);
        check_eq("minstret excludes the faulting instruction", h.dut.u_monitor.cnt_instret, 8);
        n = h.ncommit;
        repeat (20) @(negedge clk);
        check_eq("no commits while halted", h.ncommit, n);
        check_eq("event counter in halt mode", h.dut.u_monitor.cnt_fault, 1);
        rst_n = 1'b0;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        repeat (3) @(negedge clk);
        check(!h.fault_halted, "reset releases the halt");

        $display("[tb_fault_injection] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #8000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

endmodule
