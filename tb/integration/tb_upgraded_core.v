`timescale 1ns/1ps

module tb_upgraded_core;

    localparam PROGRAMS = 40;
    localparam BODY     = 16;

    reg clk;
    reg rst_n;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    core_harness #(.BPRED(0)) h_ref (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .BP_INDEX_BITS(4)) h_bim (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .BP_INDEX_BITS(2), .BP_HIST_BITS(2)) h_gsh (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .BP_INDEX_BITS(1), .LOW_POWER(0)) h_tiny (.clk(clk), .rst_n(rst_n));
    core_harness #(.BPRED(1), .BP_INDEX_BITS(3)) h_stress (.clk(clk), .rst_n(rst_n));

    `include "check.vh"
    `include "asm.vh"

    integer seed;
    integer cseed;
    integer npc_w;
    integer prog_index;
    integer i;
    integer guard;
    integer total_flush_ref;
    integer total_flush_bim;
    integer total_flush_gsh;
    integer total_flush_tiny;
    integer total_flush_stress;
    integer total_commits;
    reg [31:0] prog [0:255];
    reg [31:0] rr;
    reg [31:0] rs;
    reg [31:0] immr;
    reg [4:0]  ra;
    reg [4:0]  rb;
    reg [4:0]  rc;

    reg [31:0] cr;
    reg [31:0] cr2;
    always @(negedge clk) begin
        cr = $random(cseed);
        cr2 = $random(cseed);
        if (rst_n === 1'b1 && cr[1:0] == 2'b00) begin
            h_stress.dut.g_bpred.u_bpred.btb_valid[cr[4:2]] = 1'b1;
            h_stress.dut.g_bpred.u_bpred.btb_is_jump[cr[4:2]] = cr[5];
            h_stress.dut.g_bpred.u_bpred.btb_tag[cr[4:2]] = {27'd0, cr[8:6]};
            h_stress.dut.g_bpred.u_bpred.btb_target[cr[4:2]] = {24'd0, cr2[5:0], 2'b00};
            h_stress.dut.g_bpred.u_bpred.ctr_hi[cr[11:9]] = cr[13];
            h_stress.dut.g_bpred.u_bpred.ctr_lo[cr[11:9]] = cr[12];
        end
    end

    task emit;
        input [31:0] w;
        begin
            prog[npc_w] = w;
            npc_w = npc_w + 1;
        end
    endtask

    task random_instr;
        input [31:0] left;
        integer skip;
        integer sel;
        begin
            rr = $random(seed);
            rs = $random(seed);
            immr = $random(seed);
            ra = 1 + (rs[7:0] % 6);
            rb = rs[15:8] % 7;
            rc = rs[23:16] % 7;
            sel = rr[7:0] % 22;
            skip = 1 + (rr[15:8] % 3);
            if (skip > left + 1) skip = left + 1;
            case (sel)
                0:  emit(a_addi(ra, rb, immr));
                1:  emit(a_add(ra, rb, rc));
                2:  emit(a_sub(ra, rb, rc));
                3:  emit(a_xor(ra, rb, rc));
                4:  emit(a_and(ra, rb, rc));
                5:  emit(a_sll(ra, rb, rc));
                6:  emit(a_slt(ra, rb, rc));
                7:  emit(a_sadd(ra, rb, rc));
                8:  emit(a_cpop(ra, rb));
                9:  emit(a_lui(ra, immr[19:0]));
                10: emit(a_auipc(ra, immr[19:0]));
                11, 12: emit(a_lw(ra, 5'd0, {26'd0, immr[3:0], 2'b00}));
                13, 14: emit(a_sw(rb, 5'd0, {26'd0, immr[3:0], 2'b00}));
                15: emit(a_beq(rb, rc, skip * 4));
                16: emit(a_bne(rb, rc, skip * 4));
                17: emit(a_blt(rb, rc, skip * 4));
                18: emit(a_bgeu(rb, rc, skip * 4));
                19: emit(a_jal(5'd0, skip * 4));
                20: emit(a_srai(ra, rb, immr[4:0]));
                default: emit(a_illegal(1'b0));
            endcase
        end
    endtask

    task build_program;
        integer k;
        integer loop_start;
        integer sub_start;
        begin
            npc_w = 0;
            for (k = 1; k <= 6; k = k + 1) begin
                immr = $random(seed);
                emit(a_addi(k, 5'd0, immr));
            end
            emit(a_jal(5'd0, 20));
            sub_start = npc_w;
            for (k = 0; k < 3; k = k + 1)
                random_instr(2 - k);
            emit(a_jalr(5'd0, 5'd8, 32'd0));
            rr = $random(seed);
            emit(a_addi(5'd7, 5'd0, 2 + (rr[7:0] % 7)));
            loop_start = npc_w;
            for (k = 0; k < BODY; k = k + 1)
                random_instr(BODY - 1 - k);
            emit(a_jal(5'd8, (sub_start - npc_w) * 4));
            emit(a_addi(5'd7, 5'd7, -1));
            emit(a_bne(5'd7, 5'd0, (loop_start - npc_w) * 4));
            emit(a_sw(5'd0, 5'd0, 32'd1020));
        end
    endtask

    task load_all;
        integer k;
        reg [31:0] w;
        begin
            for (k = 0; k < 256; k = k + 1) begin
                w = (k < npc_w) ? prog[k] : 32'h00000013;
                h_ref.imem.mem[k] = w;
                h_bim.imem.mem[k] = w;
                h_gsh.imem.mem[k] = w;
                h_tiny.imem.mem[k] = w;
                h_stress.imem.mem[k] = w;
                h_ref.dmem.mem[k] = 0;
                h_bim.dmem.mem[k] = 0;
                h_gsh.dmem.mem[k] = 0;
                h_tiny.dmem.mem[k] = 0;
                h_stress.dmem.mem[k] = 0;
            end
            for (k = 1; k < 32; k = k + 1) begin
                h_ref.dut.u_regfile.regs[k] = 0;
                h_bim.dut.u_regfile.regs[k] = 0;
                h_gsh.dut.u_regfile.regs[k] = 0;
                h_tiny.dut.u_regfile.regs[k] = 0;
                h_stress.dut.u_regfile.regs[k] = 0;
            end
            h_ref.clear_logs;
            h_bim.clear_logs;
            h_gsh.clear_logs;
            h_tiny.clear_logs;
            h_stress.clear_logs;
        end
    endtask

`define CHECK_COUNTERS(H) \
    check_eq("model consistency", H.model_errors, 0); \
    check_eq("mcycle", H.dut.u_monitor.cnt_cycle, H.perf_cycles); \
    check_eq("minstret", H.dut.u_monitor.cnt_instret, H.retired_before); \
    check_eq("ex idle", H.dut.u_monitor.cnt_ex_idle + H.entries_before, H.dut.u_monitor.cnt_cycle); \
    check_eq("branches", H.dut.u_monitor.cnt_branch, H.m_branch); \
    check_eq("jumps", H.dut.u_monitor.cnt_jump, H.m_jump); \
    check_eq("control hazards", H.dut.u_monitor.cnt_control, H.m_branch + H.m_jump); \
    check_eq("mispredicts", H.dut.u_monitor.cnt_mispredict, H.m_mispredict); \
    check_eq("correct predictions", H.dut.u_monitor.cnt_correct, H.m_branch - H.m_mispredict); \
    check_eq("flushes", H.dut.u_monitor.cnt_flush, H.m_flush); \
    check_eq("legacy redirects", H.perf_redirects - (((H.m_cycle - H.p1_cyc) <= 2 && H.perf_redirects == H.m_flush + 1) ? 1 : 0), H.m_flush); \
    check_eq("load use", H.dut.u_monitor.cnt_load_use, H.m_load_use); \
    check_eq("stall cycles", H.dut.u_monitor.cnt_stall, H.m_load_use); \
    check_eq("data hazards", H.dut.u_monitor.cnt_data_hazard, H.m_data_hazard); \
    check_eq("forwards from EX/MEM", H.dut.u_monitor.cnt_fwd_exmem, H.m_fwd_exmem); \
    check_eq("forwards from MEM/WB", H.dut.u_monitor.cnt_fwd_memwb, H.m_fwd_memwb); \
    check_eq("memory accesses", H.dut.u_monitor.cnt_mem_access, H.m_mem); \
    check_eq("exceptions", H.dut.u_monitor.cnt_exception, H.m_exceptions); \
    check_eq("register writes", H.dut.u_monitor.cnt_rf_write, H.m_rf_write); \
    check_eq("no faults", H.dut.u_monitor.cnt_fault, 0);

`define CHECK_SAME(H) \
    check_eq("commits up to done", H.done_commit, h_ref.done_commit); \
    for (i = 0; i < h_ref.done_commit; i = i + 1) \
        check_eq("commit stream", H.commit_log[i], h_ref.commit_log[i]); \
    check_eq("store count", H.nstore, h_ref.nstore); \
    for (i = 0; i < h_ref.nstore; i = i + 1) \
        check_eq("store stream", H.store_log[i], h_ref.store_log[i]); \
    for (i = 1; i < 32; i = i + 1) \
        check_eq("final register", H.dut.u_regfile.regs[i], h_ref.dut.u_regfile.regs[i]); \
    for (i = 0; i < 64; i = i + 1) \
        check_eq("final memory", H.dmem.mem[i], h_ref.dmem.mem[i]);

    task run_one;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            @(negedge clk);
            load_all;
            repeat (2) @(negedge clk);
            rst_n = 1'b1;
            guard = 0;
            while (!(h_ref.done_seen && h_bim.done_seen && h_gsh.done_seen &&
                     h_tiny.done_seen && h_stress.done_seen) && guard < 3000) begin
                @(negedge clk);
                guard = guard + 1;
            end
            check(guard < 3000, "program finished in every core");
            repeat (12) @(negedge clk);
            #1;
        end
    endtask

    initial begin
        $dumpfile("sim/tb_upgraded_core.vcd");
        $dumpvars(0, h_bim.dut.g_bpred.u_bpred);
    end

    initial begin
        checks = 0;
        failures = 0;
        seed = 32'h5EED;
        cseed = 32'hBAD1;
        total_flush_ref = 0; total_flush_bim = 0; total_flush_gsh = 0;
        total_flush_tiny = 0; total_flush_stress = 0; total_commits = 0;
        h_stress.allow_false_taken = 1;
        rst_n = 1'b0;
        for (prog_index = 0; prog_index < PROGRAMS; prog_index = prog_index + 1) begin
            build_program;
            run_one;
            `CHECK_SAME(h_bim)
            `CHECK_SAME(h_gsh)
            `CHECK_SAME(h_tiny)
            `CHECK_SAME(h_stress)
            `CHECK_COUNTERS(h_ref)
            `CHECK_COUNTERS(h_bim)
            `CHECK_COUNTERS(h_gsh)
            `CHECK_COUNTERS(h_tiny)
            `CHECK_COUNTERS(h_stress)
            total_flush_ref = total_flush_ref + h_ref.m_flush;
            total_flush_bim = total_flush_bim + h_bim.m_flush;
            total_flush_gsh = total_flush_gsh + h_gsh.m_flush;
            total_flush_tiny = total_flush_tiny + h_tiny.m_flush;
            total_flush_stress = total_flush_stress + h_stress.m_flush;
            total_commits = total_commits + h_ref.done_commit;
        end

        build_program;
        @(negedge clk);
        rst_n = 1'b0;
        @(negedge clk);
        load_all;
        @(negedge clk);
        rst_n = 1'b1;
        repeat (37) @(negedge clk);
        rst_n = 1'b0;
        #1;
        check_eq("reset clears mcycle", h_bim.dut.u_monitor.cnt_cycle, 0);
        check_eq("reset clears minstret", h_bim.dut.u_monitor.cnt_instret, 0);
        check_eq("reset clears branches", h_bim.dut.u_monitor.cnt_branch, 0);
        check_eq("reset empties the BTB", h_bim.dut.g_bpred.u_bpred.btb_valid, 0);
        run_one;
        `CHECK_SAME(h_bim)
        `CHECK_COUNTERS(h_bim)

        $display("INFO committed instructions (reference)=%0d", total_commits);
        $display("INFO pipeline flushes: static=%0d bimodal16=%0d gshare4=%0d bimodal2=%0d corrupted=%0d",
                 total_flush_ref, total_flush_bim, total_flush_gsh, total_flush_tiny, total_flush_stress);
        $display("[tb_upgraded_core] programs=%0d checks=%0d failures=%0d", PROGRAMS + 1, checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #5000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

endmodule
