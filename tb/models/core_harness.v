`timescale 1ns/1ps

module core_harness #(
    parameter LOW_POWER     = 1,
    parameter BPRED         = 0,
    parameter BP_INDEX_BITS = 4,
    parameter BP_HIST_BITS  = 0
) (
    input wire clk,
    input wire rst_n
);

    wire [31:0] imem_addr;
    wire [31:0] imem_rdata;
    wire [31:0] dmem_addr;
    wire [31:0] dmem_wdata;
    wire        dmem_re;
    wire        dmem_we;
    wire [3:0]  dmem_be;
    wire [31:0] dmem_rdata;
    wire        retire;
    wire        illegal_instr;
    wire        commit_reg_write;
    wire [4:0]  commit_rd;
    wire [31:0] commit_wdata;
    wire [31:0] perf_cycles;
    wire [31:0] perf_instret;
    wire [31:0] perf_load_use_stalls;
    wire [31:0] perf_redirects;
    wire [31:0] perf_illegal;
    wire        dmem_wparity;
    wire        fault_detected;
    wire        fault_halted;

    riscv_core #(
        .LOW_POWER(LOW_POWER), .BPRED(BPRED),
        .BP_INDEX_BITS(BP_INDEX_BITS), .BP_HIST_BITS(BP_HIST_BITS)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_re(dmem_re), .dmem_we(dmem_we),
        .dmem_be(dmem_be), .dmem_rdata(dmem_rdata),
        .retire(retire), .illegal_instr(illegal_instr), .commit_reg_write(commit_reg_write),
        .commit_rd(commit_rd), .commit_wdata(commit_wdata),
        .perf_cycles(perf_cycles), .perf_instret(perf_instret),
        .perf_load_use_stalls(perf_load_use_stalls), .perf_redirects(perf_redirects),
        .perf_illegal(perf_illegal),
        .imem_rparity(1'b0), .dmem_rparity(1'b0), .dmem_wparity(dmem_wparity),
        .fault_detected(fault_detected), .fault_halted(fault_halted)
    );

    sim_imem #(.DEPTH(1024)) imem (.addr(imem_addr), .rdata(imem_rdata));
    sim_dmem #(.DEPTH(1024)) dmem (
        .clk(clk), .addr(dmem_addr), .wdata(dmem_wdata), .re(dmem_re), .we(dmem_we),
        .be(dmem_be), .rdata(dmem_rdata)
    );

    reg [38:0] commit_log [0:4095];
    reg [63:0] store_log [0:4095];
    integer ncommit;
    integer nstore;
    integer done_commit;
    reg     done_seen;

    integer m_cycle;
    integer m_entries;
    integer m_retired;
    integer m_exceptions;
    integer m_branch;
    integer m_jump;
    integer m_mem;
    integer m_mispredict;
    integer m_flush;
    integer m_load_use;
    integer m_data_hazard;
    integer m_fwd_exmem;
    integer m_fwd_memwb;
    integer m_rf_write;
    integer model_errors;
    integer allow_false_taken;

    integer p1_cyc;
    integer p2_cyc;
    reg [4:0] p1_rd;
    reg [4:0] p2_rd;
    reg       p1_load;
    reg       p1_control;
    reg       p1_branch;

    reg [31:0] ins;
    reg [6:0]  opc;
    reg        legal;
    reg        use1;
    reg        use2;
    reg        writes;
    reg [4:0]  src1;
    reg [4:0]  src2;
    reg        lu;
    integer    gap;
    integer    a_ex;
    integer    a_wb;
    integer    b_ex;
    integer    b_wb;
    integer    entries_before;
    integer    retired_before;

    task clear_logs;
        begin
            ncommit = 0; nstore = 0; done_seen = 0; done_commit = 0;
            m_cycle = 0; m_entries = 0; m_retired = 0; m_exceptions = 0; m_branch = 0;
            m_jump = 0; m_mem = 0; m_mispredict = 0; m_flush = 0; m_load_use = 0;
            m_data_hazard = 0; m_fwd_exmem = 0; m_fwd_memwb = 0; m_rf_write = 0;
            model_errors = 0; entries_before = 0; retired_before = 0;
            p1_cyc = -10; p2_cyc = -10; p1_rd = 0; p2_rd = 0; p1_load = 0; p1_control = 0;
            p1_branch = 0;
        end
    endtask

    initial begin
        allow_false_taken = 0;
        clear_logs;
    end

    always @(negedge clk) begin
        if (dut.rst_sync_n === 1'b1) begin
            m_cycle = m_cycle + 1;
            entries_before = m_entries;
            retired_before = m_retired;
            if (retire || illegal_instr) begin
                commit_log[ncommit] = {illegal_instr, commit_reg_write,
                                       commit_reg_write ? commit_rd : 5'd0,
                                       commit_reg_write ? commit_wdata : 32'd0};
                ncommit = ncommit + 1;
                if (retire) m_retired = m_retired + 1;
                if (illegal_instr) m_exceptions = m_exceptions + 1;
                if (commit_reg_write) m_rf_write = m_rf_write + 1;
            end
            if (dmem_we) begin
                store_log[nstore] = {dmem_addr, dmem_wdata};
                nstore = nstore + 1;
                if (dmem_addr == 32'd1020 && !done_seen) begin
                    done_seen = 1;
                    done_commit = ncommit;
                end
            end
            if (dut.id_ex_valid) begin
                ins = imem.mem[dut.id_ex_pc[11:2]];
                opc = ins[6:0];
                src1 = ins[19:15];
                src2 = ins[24:20];
                legal = !dut.id_ex_illegal;
                use1 = legal && (opc == 7'h33 || opc == 7'h13 || opc == 7'h03 || opc == 7'h23 ||
                                 opc == 7'h63 || opc == 7'h67 || opc == 7'h0B);
                use2 = legal && (opc == 7'h33 || opc == 7'h23 || opc == 7'h63 ||
                                 (opc == 7'h0B && ins[14:12] == 3'b000));
                writes = legal && (opc == 7'h33 || opc == 7'h13 || opc == 7'h03 || opc == 7'h37 ||
                                   opc == 7'h17 || opc == 7'h6F || opc == 7'h67 || opc == 7'h0B);
                lu = p1_load && p1_rd != 0 && ((use1 && src1 == p1_rd) || (use2 && src2 == p1_rd));
                gap = m_cycle - p1_cyc - 1;
                if (m_entries > 0) begin
                    if (gap == 2) begin
                        m_flush = m_flush + 1;
                        if (p1_branch) m_mispredict = m_mispredict + 1;
                        if (!p1_control && allow_false_taken == 0) model_errors = model_errors + 1;
                    end else if (gap == 1) begin
                        m_load_use = m_load_use + 1;
                        if (!lu) model_errors = model_errors + 1;
                    end else if (gap != 0 || lu) begin
                        model_errors = model_errors + 1;
                    end
                end

                a_ex = 0; a_wb = 0; b_ex = 0; b_wb = 0;
                if (use1 && src1 != 0) begin
                    if (p1_rd == src1 && gap == 0) a_ex = 1;
                    else if ((p1_rd == src1 && gap == 1) || (p2_rd == src1 && m_cycle - p2_cyc == 2)) a_wb = 1;
                end
                if (use2 && src2 != 0) begin
                    if (p1_rd == src2 && gap == 0) b_ex = 1;
                    else if ((p1_rd == src2 && gap == 1) || (p2_rd == src2 && m_cycle - p2_cyc == 2)) b_wb = 1;
                end
                m_fwd_exmem = m_fwd_exmem + a_ex + b_ex;
                m_fwd_memwb = m_fwd_memwb + a_wb + b_wb;
                if (a_ex + a_wb + b_ex + b_wb > 0) m_data_hazard = m_data_hazard + 1;
                if (legal && (opc == 7'h03 || opc == 7'h23)) m_mem = m_mem + 1;
                if (legal && opc == 7'h63) m_branch = m_branch + 1;
                if (legal && (opc == 7'h6F || opc == 7'h67)) m_jump = m_jump + 1;
                p2_cyc = p1_cyc;
                p2_rd = p1_rd;
                p1_cyc = m_cycle;
                p1_rd = writes ? ins[11:7] : 5'd0;
                p1_load = legal && opc == 7'h03;
                p1_branch = legal && opc == 7'h63;
                p1_control = legal && (opc == 7'h63 || opc == 7'h6F || opc == 7'h67);
                m_entries = m_entries + 1;
            end
        end
    end

endmodule
