`timescale 1ns/1ps

module tb_riscv_core;

    parameter LOW_POWER = 1;

    localparam TRMAX = 1024;
    localparam PMAX  = 256;

    reg         clk;
    reg         rst_n;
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

    riscv_core #(.LOW_POWER(LOW_POWER)) dut (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata),
        .dmem_re(dmem_re), .dmem_we(dmem_we), .dmem_be(dmem_be), .dmem_rdata(dmem_rdata),
        .retire(retire), .illegal_instr(illegal_instr),
        .commit_reg_write(commit_reg_write), .commit_rd(commit_rd), .commit_wdata(commit_wdata),
        .perf_cycles(perf_cycles), .perf_instret(perf_instret),
        .perf_load_use_stalls(perf_load_use_stalls), .perf_redirects(perf_redirects),
        .perf_illegal(perf_illegal),
        .imem_rparity(1'b0), .dmem_rparity(1'b0), .dmem_wparity(), .fault_detected(), .fault_halted()
    );

    sim_imem #(.DEPTH(1024)) u_imem (.addr(imem_addr), .rdata(imem_rdata));

    sim_dmem #(.DEPTH(1024)) u_dmem (
        .clk(clk), .addr(dmem_addr), .wdata(dmem_wdata),
        .re(dmem_re), .we(dmem_we), .be(dmem_be), .rdata(dmem_rdata)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "asm.vh"

    integer checks;
    integer failures;
    integer progs_run;
    integer agg_instr;
    integer agg_cycles;
    integer agg_stalls;
    integer agg_redirects;
    integer total_retired;
    integer total_cycles;
    integer seed;
    reg [8*32-1:0] pname;

    reg [31:0] prog [0:PMAX-1];
    integer    nprog;

    reg [31:0] xr [0:31];
    reg [31:0] iss_mem [0:1023];

    reg [31:0] tr_pc    [0:TRMAX-1];
    reg [31:0] tr_ins   [0:TRMAX-1];
    reg        tr_ill   [0:TRMAX-1];
    reg        tr_wr    [0:TRMAX-1];
    reg [4:0]  tr_rd    [0:TRMAX-1];
    reg [31:0] tr_wval  [0:TRMAX-1];
    reg        tr_ld    [0:TRMAX-1];
    reg        tr_st    [0:TRMAX-1];
    reg [31:0] tr_saddr [0:TRMAX-1];
    reg [31:0] tr_sdata [0:TRMAX-1];
    reg        tr_u1    [0:TRMAX-1];
    reg        tr_u2    [0:TRMAX-1];
    reg [4:0]  tr_r1    [0:TRMAX-1];
    reg [4:0]  tr_r2    [0:TRMAX-1];
    reg        tr_red   [0:TRMAX-1];
    integer    tr_wcyc  [0:TRMAX-1];
    integer    tr_stl   [0:TRMAX-1];
    integer    st_idx   [0:TRMAX-1];

    integer ntr;
    integer exp_stalls;
    integer exp_redirects;
    integer exp_illegal;
    integer exp_stores;
    integer exp_last_cyc;

    reg [31:0] ins;
    reg [6:0]  op;
    reg [4:0]  rd_f;
    reg [2:0]  f3;
    reg [4:0]  r1f;
    reg [4:0]  r2f;
    reg [6:0]  f7;
    reg [31:0] va;
    reg [31:0] vb;
    reg [31:0] pcv;
    reg [31:0] npc;
    reg [31:0] wv;
    reg        wr_f;
    reg        ill_f;
    reg        ld_f;
    reg        st_f;
    reg        u1_f;
    reg        u2_f;
    reg        red_f;
    reg [31:0] saddr_f;
    reg [31:0] sdata_f;
    reg [31:0] imm_i;
    reg [31:0] imm_s;
    reg [31:0] imm_b;
    reg [31:0] imm_u;
    reg [31:0] imm_j;
    reg        take;
    reg [31:0] ea;
    integer    ii;
    integer    sc;

    function [31:0] m_sadd;
        input [31:0] x;
        input [31:0] y;
        reg signed [32:0] t;
        begin
            t = $signed({x[31], x}) + $signed({y[31], y});
            if (t > 33'sd2147483647)
                m_sadd = 32'h7FFFFFFF;
            else if (t < -33'sd2147483648)
                m_sadd = 32'h80000000;
            else
                m_sadd = t[31:0];
        end
    endfunction

    function [31:0] m_cpop;
        input [31:0] x;
        integer j;
        integer c;
        begin
            c = 0;
            for (j = 0; j < 32; j = j + 1)
                if (x[j]) c = c + 1;
            m_cpop = c;
        end
    endfunction

    task iss_run;
        begin
            for (ii = 0; ii < 32; ii = ii + 1) xr[ii] = 32'd0;
            for (ii = 0; ii < 1024; ii = ii + 1) iss_mem[ii] = 32'd0;
            pcv = 32'd0;
            ntr = 0;
            exp_stores = 0;
            while ((pcv >> 2) < nprog && ntr < TRMAX) begin
                ins   = prog[pcv >> 2];
                op    = ins[6:0];
                rd_f  = ins[11:7];
                f3    = ins[14:12];
                r1f   = ins[19:15];
                r2f   = ins[24:20];
                f7    = ins[31:25];
                va    = xr[r1f];
                vb    = xr[r2f];
                imm_i = {{20{ins[31]}}, ins[31:20]};
                imm_s = {{20{ins[31]}}, ins[31:25], ins[11:7]};
                imm_b = {{19{ins[31]}}, ins[31], ins[7], ins[30:25], ins[11:8], 1'b0};
                imm_u = {ins[31:12], 12'd0};
                imm_j = {{11{ins[31]}}, ins[31], ins[19:12], ins[20], ins[30:21], 1'b0};
                npc = pcv + 32'd4;
                wr_f = 1'b0; wv = 32'd0; ill_f = 1'b0; ld_f = 1'b0; st_f = 1'b0;
                u1_f = 1'b0; u2_f = 1'b0; red_f = 1'b0; saddr_f = 32'd0; sdata_f = 32'd0;
                case (op)
                    7'b0110011: begin
                        wr_f = 1'b1; u1_f = 1'b1; u2_f = 1'b1;
                        case (f3)
                            3'b000: begin
                                if (f7 == 7'b0000000) wv = va + vb;
                                else if (f7 == 7'b0100000) wv = va - vb;
                                else ill_f = 1'b1;
                            end
                            3'b001: begin wv = va << vb[4:0]; if (f7 != 7'b0) ill_f = 1'b1; end
                            3'b010: begin wv = ($signed(va) < $signed(vb)) ? 32'd1 : 32'd0; if (f7 != 7'b0) ill_f = 1'b1; end
                            3'b011: begin wv = (va < vb) ? 32'd1 : 32'd0; if (f7 != 7'b0) ill_f = 1'b1; end
                            3'b100: begin wv = va ^ vb; if (f7 != 7'b0) ill_f = 1'b1; end
                            3'b101: begin
                                if (f7 == 7'b0000000) wv = va >> vb[4:0];
                                else if (f7 == 7'b0100000) wv = $signed(va) >>> vb[4:0];
                                else ill_f = 1'b1;
                            end
                            3'b110: begin wv = va | vb; if (f7 != 7'b0) ill_f = 1'b1; end
                            default: begin wv = va & vb; if (f7 != 7'b0) ill_f = 1'b1; end
                        endcase
                    end
                    7'b0010011: begin
                        wr_f = 1'b1; u1_f = 1'b1;
                        case (f3)
                            3'b000: wv = va + imm_i;
                            3'b010: wv = ($signed(va) < $signed(imm_i)) ? 32'd1 : 32'd0;
                            3'b011: wv = (va < imm_i) ? 32'd1 : 32'd0;
                            3'b100: wv = va ^ imm_i;
                            3'b110: wv = va | imm_i;
                            3'b111: wv = va & imm_i;
                            3'b001: begin wv = va << ins[24:20]; if (f7 != 7'b0) ill_f = 1'b1; end
                            default: begin
                                if (f7 == 7'b0000000) wv = va >> ins[24:20];
                                else if (f7 == 7'b0100000) wv = $signed(va) >>> ins[24:20];
                                else ill_f = 1'b1;
                            end
                        endcase
                    end
                    7'b0110111: begin wr_f = 1'b1; wv = imm_u; end
                    7'b0010111: begin wr_f = 1'b1; wv = pcv + imm_u; end
                    7'b0000011: begin
                        wr_f = 1'b1; u1_f = 1'b1; ld_f = 1'b1;
                        if (f3 != 3'b010) ill_f = 1'b1;
                        else begin
                            ea = va + imm_i;
                            wv = iss_mem[ea[11:2]];
                        end
                    end
                    7'b0100011: begin
                        u1_f = 1'b1; u2_f = 1'b1; st_f = 1'b1;
                        if (f3 != 3'b010) begin ill_f = 1'b1; st_f = 1'b0; end
                        else begin
                            ea = va + imm_s;
                            saddr_f = ea; sdata_f = vb;
                            iss_mem[ea[11:2]] = vb;
                        end
                    end
                    7'b1100011: begin
                        u1_f = 1'b1; u2_f = 1'b1;
                        case (f3)
                            3'b000: take = (va == vb);
                            3'b001: take = (va != vb);
                            3'b100: take = ($signed(va) < $signed(vb));
                            3'b101: take = ($signed(va) >= $signed(vb));
                            3'b110: take = (va < vb);
                            3'b111: take = (va >= vb);
                            default: begin take = 1'b0; ill_f = 1'b1; end
                        endcase
                        if (take) begin npc = pcv + imm_b; red_f = 1'b1; end
                    end
                    7'b1101111: begin
                        wr_f = 1'b1; wv = pcv + 32'd4; npc = pcv + imm_j; red_f = 1'b1;
                    end
                    7'b1100111: begin
                        wr_f = 1'b1; u1_f = 1'b1; wv = pcv + 32'd4;
                        ea = va + imm_i;
                        npc = {ea[31:1], 1'b0}; red_f = 1'b1;
                        if (f3 != 3'b000) ill_f = 1'b1;
                    end
                    7'b0001011: begin
                        wr_f = 1'b1; u1_f = 1'b1;
                        if (f3 == 3'b000 && f7 == 7'b0) begin
                            u2_f = 1'b1; wv = m_sadd(va, vb);
                        end else if (f3 == 3'b001 && f7 == 7'b0 && r2f == 5'd0)
                            wv = m_cpop(va);
                        else
                            ill_f = 1'b1;
                    end
                    default: ill_f = 1'b1;
                endcase
                if (ill_f) begin
                    wr_f = 1'b0; ld_f = 1'b0; u1_f = 1'b0; u2_f = 1'b0; red_f = 1'b0;
                    npc = pcv + 32'd4;
                end
                tr_pc[ntr] = pcv; tr_ins[ntr] = ins; tr_ill[ntr] = ill_f;
                tr_wr[ntr] = wr_f & (rd_f != 5'd0); tr_rd[ntr] = rd_f; tr_wval[ntr] = wv;
                tr_ld[ntr] = ld_f; tr_st[ntr] = st_f; tr_saddr[ntr] = saddr_f; tr_sdata[ntr] = sdata_f;
                tr_u1[ntr] = u1_f; tr_u2[ntr] = u2_f; tr_r1[ntr] = r1f; tr_r2[ntr] = r2f;
                tr_red[ntr] = red_f;
                if (st_f) begin st_idx[exp_stores] = ntr; exp_stores = exp_stores + 1; end
                if (wr_f && !ill_f && rd_f != 5'd0) xr[rd_f] = wv;
                pcv = npc;
                ntr = ntr + 1;
            end
        end
    endtask

    task oracle_run;
        integer f;
        integer stl;
        begin
            f = 1;
            exp_stalls = 0;
            exp_redirects = 0;
            exp_illegal = 0;
            for (ii = 0; ii < ntr; ii = ii + 1) begin
                stl = 0;
                if (ii > 0)
                    if (tr_ld[ii-1] && !tr_ill[ii-1] && tr_rd[ii-1] != 5'd0 &&
                        ((tr_u1[ii] && tr_r1[ii] == tr_rd[ii-1]) || (tr_u2[ii] && tr_r2[ii] == tr_rd[ii-1])))
                        stl = 1;
                tr_stl[ii] = stl;
                tr_wcyc[ii] = f + 4 + stl;
                exp_stalls = exp_stalls + stl;
                if (tr_ill[ii]) exp_illegal = exp_illegal + 1;
                if (tr_red[ii]) begin
                    exp_redirects = exp_redirects + 1;
                    f = f + 3 + stl;
                end else
                    f = f + 1 + stl;
            end
            exp_last_cyc = (ntr > 0) ? tr_wcyc[ntr-1] : 0;
        end
    endtask

    integer cyc;
    integer ev;
    integer ret_obs;
    integer ill_obs;
    integer ret_all;
    integer ill_all;
    integer sk;
    integer stall_obs;
    integer red_obs;
    integer final_cyc;
    integer snap_stall;
    integer snap_red;
    integer limit;
    reg     fin;
    integer wi;

    task chk;
        input ok;
        input [8*24-1:0] what;
        begin
            checks = checks + 1;
            if (!ok) begin
                failures = failures + 1;
                if (failures <= 60)
                    $display("FAIL [%0s] cycle=%0d check=%0s", pname, cyc, what);
            end
        end
    endtask

    task chk_val;
        input [8*24-1:0] what;
        input [31:0] got;
        input [31:0] want;
        begin
            checks = checks + 1;
            if (got !== want) begin
                failures = failures + 1;
                if (failures <= 60)
                    $display("FAIL [%0s] cycle=%0d check=%0s expected=%h got=%h", pname, cyc, what, want, got);
            end
        end
    endtask

    task monitor;
        begin
            chk_val("perf cycles", perf_cycles, cyc);
            chk_val("perf instret", perf_instret, ret_all);
            chk_val("perf stalls", perf_load_use_stalls, stall_obs);
            chk_val("perf redirects", perf_redirects, red_obs);
            chk_val("perf illegal", perf_illegal, ill_all);
            cyc = cyc + 1;
            if (retire) ret_all = ret_all + 1;
            if (illegal_instr) ill_all = ill_all + 1;
            if (dut.load_use_stall) stall_obs = stall_obs + 1;
            if (dut.redirect_taken) red_obs = red_obs + 1;
            chk(!(dut.load_use_stall && dut.redirect_taken), "stall+redirect excl");
            chk((^{retire, illegal_instr, dmem_we, dmem_re, commit_reg_write, dut.redirect_taken, dut.load_use_stall}) !== 1'bx, "no X on controls");
            chk(imem_addr[1:0] == 2'b00, "fetch aligned");
            chk(!(retire && illegal_instr), "retire/illegal excl");
            if (retire || illegal_instr) begin
                if (ev < ntr) begin
                    chk(illegal_instr == tr_ill[ev], "illegal flag");
                    chk(retire == !tr_ill[ev], "retire flag");
                    chk_val("retire cycle", cyc, tr_wcyc[ev]);
                    chk(commit_reg_write == tr_wr[ev], "commit_reg_write");
                    if (tr_wr[ev] && commit_reg_write) begin
                        chk_val("commit_rd", {27'd0, commit_rd}, {27'd0, tr_rd[ev]});
                        chk_val("commit_wdata", commit_wdata, tr_wval[ev]);
                    end
                    if (retire) ret_obs = ret_obs + 1;
                    if (illegal_instr) ill_obs = ill_obs + 1;
                end else begin
                    chk(!illegal_instr, "no illegal in padding");
                    chk(!commit_reg_write, "no write in padding");
                end
                ev = ev + 1;
            end
            if (dmem_we) begin
                chk(dmem_be == 4'b1111, "store byte enable");
                if (sk < exp_stores) begin
                    chk_val("store addr", dmem_addr, tr_saddr[st_idx[sk]]);
                    chk_val("store data", dmem_wdata, tr_sdata[st_idx[sk]]);
                    chk_val("store cycle", cyc, tr_wcyc[st_idx[sk]] - 1);
                end else
                    chk(1'b0, "unexpected store");
                sk = sk + 1;
            end
        end
    endtask

    task compare_state;
        begin
            for (wi = 1; wi < 32; wi = wi + 1)
                chk_val("register", dut.u_regfile.regs[wi], xr[wi]);
            for (wi = 0; wi < 128; wi = wi + 1)
                chk_val("memory word", u_dmem.mem[wi], iss_mem[wi]);
        end
    endtask

    task do_reset;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            for (wi = 0; wi < 1024; wi = wi + 1) begin
                u_imem.mem[wi] = 32'h00000013;
                u_dmem.mem[wi] = 32'd0;
            end
            for (wi = 0; wi < nprog; wi = wi + 1)
                u_imem.mem[wi] = prog[wi];
            for (wi = 1; wi < 32; wi = wi + 1)
                dut.u_regfile.regs[wi] = 32'd0;
            repeat (3) @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    task run_program;
        begin
            iss_run;
            oracle_run;
            do_reset;
            cyc = 0; ev = 0; ret_obs = 0; ill_obs = 0; ret_all = 0; ill_all = 0; sk = 0;
            stall_obs = 0; red_obs = 0; final_cyc = -1; fin = 1'b0;
            snap_stall = 0; snap_red = 0;
            limit = exp_last_cyc + 60;
            while (!fin) begin
                @(negedge clk);
                if (dut.rst_sync_n === 1'b1) begin
                    monitor;
                    if (final_cyc >= 0) begin
                        compare_state;
                        if (cyc >= final_cyc + 14) fin = 1'b1;
                    end else if (ev >= ntr) begin
                        final_cyc = cyc;
                        snap_stall = stall_obs;
                        snap_red = red_obs;
                    end
                    if (cyc > limit && !fin) begin
                        chk(1'b0, "timeout, no final retire");
                        fin = 1'b1;
                    end
                end
            end
            chk_val("retire count", ret_obs, ntr - exp_illegal);
            chk_val("illegal count", ill_obs, exp_illegal);
            chk_val("store count", sk, exp_stores);
            chk_val("stalls at final", snap_stall, exp_stalls);
            chk_val("redirects at final", snap_red, exp_redirects);
            chk_val("stalls after drain", stall_obs, exp_stalls);
            chk_val("redirects after drain", red_obs, exp_redirects);
            chk_val("final retire cycle", final_cyc, exp_last_cyc);
            if (pname != "random")
                $display("PERF %0s: instructions=%0d cycles=%0d cpi_x1000=%0d load_use_stalls=%0d redirects=%0d",
                         pname, ntr, final_cyc, (final_cyc * 1000) / ntr, snap_stall, snap_red);
            else begin
                agg_instr = agg_instr + ntr;
                agg_cycles = agg_cycles + final_cyc;
                agg_stalls = agg_stalls + snap_stall;
                agg_redirects = agg_redirects + snap_red;
            end
            progs_run = progs_run + 1;
            total_retired = total_retired + ntr;
            total_cycles = total_cycles + exp_last_cyc;
        end
    endtask

    task begin_prog;
        input [8*32-1:0] nm;
        begin
            pname = nm;
            nprog = 0;
        end
    endtask

    task P;
        input [31:0] w;
        begin
            prog[nprog] = w;
            nprog = nprog + 1;
        end
    endtask

    integer k;
    integer rn;
    integer skip_words;
    integer sel;
    reg [31:0] rr;
    reg [31:0] rs;
    reg [4:0]  ra;
    reg [4:0]  rb;
    reg [4:0]  rc;
    reg [31:0] immr;

    task gen_random;
        input [31:0] n;
        integer i;
        begin
            nprog = 0;
            for (i = 0; i < n; i = i + 1) begin
                rr = $random(seed);
                rs = $random(seed);
                ra = 1 + (rs[3:0] % 6);
                rb = rs[7:4] % 7;
                rc = rs[11:8] % 7;
                immr = $random(seed);
                sel = rr[7:0] % 40;
                skip_words = 1 + (rr[15:8] % 3);
                if (i + skip_words > n) skip_words = n - i;
                case (sel)
                    0:  P(a_addi(ra, rb, immr));
                    1:  P(a_addi(ra, rb, immr));
                    2:  P(a_add(ra, rb, rc));
                    3:  P(a_sub(ra, rb, rc));
                    4:  P(a_xor(ra, rb, rc));
                    5:  P(a_or(ra, rb, rc));
                    6:  P(a_and(ra, rb, rc));
                    7:  P(a_sll(ra, rb, rc));
                    8:  P(a_srl(ra, rb, rc));
                    9:  P(a_sra(ra, rb, rc));
                    10: P(a_slt(ra, rb, rc));
                    11: P(a_sltu(ra, rb, rc));
                    12: P(a_slli(ra, rb, immr[4:0]));
                    13: P(a_srli(ra, rb, immr[4:0]));
                    14: P(a_srai(ra, rb, immr[4:0]));
                    15: P(a_lui(ra, immr[19:0]));
                    16: P(a_auipc(ra, immr[19:0]));
                    17: P(a_sadd(ra, rb, rc));
                    18: P(a_sadd(ra, rb, rc));
                    19: P(a_cpop(ra, rb));
                    20: P(a_cpop(ra, rb));
                    21: P(a_lw(ra, 5'd0, {26'd0, immr[3:0], 2'b00}));
                    22: P(a_lw(ra, 5'd0, {26'd0, immr[3:0], 2'b00}));
                    23: P(a_lw(ra, 5'd0, {26'd0, immr[3:0], 2'b00}));
                    24: P(a_sw(rb, 5'd0, {26'd0, immr[3:0], 2'b00}));
                    25: P(a_sw(rb, 5'd0, {26'd0, immr[3:0], 2'b00}));
                    26: P(a_beq(rb, rc, skip_words * 4));
                    27: P(a_bne(rb, rc, skip_words * 4));
                    28: P(a_blt(rb, rc, skip_words * 4));
                    29: P(a_bge(rb, rc, skip_words * 4));
                    30: P(a_bltu(rb, rc, skip_words * 4));
                    31: P(a_bgeu(rb, rc, skip_words * 4));
                    32: P(a_jal(rs[16] ? ra : 5'd0, skip_words * 4));
                    33: P(a_slti(ra, rb, immr));
                    34: P(a_sltiu(ra, rb, immr));
                    35: P(a_xori(ra, rb, immr));
                    36: P(a_ori(ra, rb, immr));
                    37: P(a_andi(ra, rb, immr));
                    38: P(a_addi(ra, 5'd0, immr[7:0]));
                    default: P(a_illegal(1'b0));
                endcase
            end
        end
    endtask

    task directed_programs;
        begin
            begin_prog("reference program");
            P(a_addi(1,0,5)); P(a_addi(2,1,3)); P(a_add(3,1,2)); P(a_sw(3,0,0));
            P(a_lw(4,0,0)); P(a_addi(5,4,1)); P(a_addi(6,0,14)); P(a_beq(5,6,12));
            P(a_addi(7,0,99)); P(a_addi(7,0,98)); P(a_addi(8,0,1));
            run_program;
            chk_val("ref x1", xr[1], 32'd5);
            chk_val("ref x2", xr[2], 32'd8);
            chk_val("ref x3", xr[3], 32'd13);
            chk_val("ref x4", xr[4], 32'd13);
            chk_val("ref x5", xr[5], 32'd14);
            chk_val("ref x6", xr[6], 32'd14);
            chk_val("ref x7", xr[7], 32'd0);
            chk_val("ref x8", xr[8], 32'd1);
            chk_val("ref mem0", iss_mem[0], 32'd13);
            chk_val("ref instret", ntr, 9);
            chk_val("ref stalls", exp_stalls, 1);
            chk_val("ref redirects", exp_redirects, 1);
            chk_val("ref illegal", exp_illegal, 0);
            chk_val("ref wb0", tr_wcyc[0], 5);
            chk_val("ref wb1", tr_wcyc[1], 6);
            chk_val("ref wb2", tr_wcyc[2], 7);
            chk_val("ref wb3", tr_wcyc[3], 8);
            chk_val("ref wb4", tr_wcyc[4], 9);
            chk_val("ref wb5", tr_wcyc[5], 11);
            chk_val("ref wb6", tr_wcyc[6], 12);
            chk_val("ref wb7", tr_wcyc[7], 13);
            chk_val("ref wb8", tr_wcyc[8], 16);

            begin_prog("single instruction");
            P(a_addi(1,0,42));
            run_program;
            chk_val("single cycles", exp_last_cyc, 5);

            begin_prog("alu ops");
            P(a_addi(1,0,-7)); P(a_addi(2,0,12)); P(a_addi(3,0,3)); P(a_nop(1'b0)); P(a_nop(1'b0)); P(a_nop(1'b0));
            P(a_add(4,1,2)); P(a_sub(5,1,2)); P(a_sll(6,2,3)); P(a_srl(7,1,3)); P(a_sra(8,1,3));
            P(a_slt(9,1,2)); P(a_sltu(10,1,2)); P(a_xor(11,1,2)); P(a_or(12,1,2)); P(a_and(13,1,2));
            P(a_slti(14,1,0)); P(a_sltiu(15,1,1)); P(a_xori(16,1,255)); P(a_ori(17,2,240)); P(a_andi(18,1,15));
            P(a_slli(19,2,4)); P(a_srli(20,1,4)); P(a_srai(21,1,4)); P(a_lui(22,32'h12345)); P(a_auipc(23,32'h00001));
            run_program;

            begin_prog("forward ex/mem");
            P(a_addi(1,0,1)); P(a_add(2,1,1)); P(a_add(3,2,1)); P(a_add(4,3,2)); P(a_sub(5,4,3));
            run_program;

            begin_prog("forward mem/wb");
            P(a_addi(1,0,9)); P(a_addi(2,0,4)); P(a_add(3,1,2)); P(a_nop(1'b0)); P(a_add(4,3,1)); P(a_sub(5,4,3));
            run_program;

            begin_prog("load use variants");
            P(a_addi(1,0,77)); P(a_sw(1,0,8)); P(a_lw(2,0,8)); P(a_add(3,2,1)); P(a_lw(4,0,8)); P(a_add(5,1,4));
            P(a_lw(6,0,8)); P(a_sw(6,0,12)); P(a_lw(7,0,12)); P(a_nop(1'b0)); P(a_add(8,7,7));
            run_program;

            begin_prog("load use branch");
            P(a_addi(1,0,5)); P(a_sw(1,0,0)); P(a_lw(2,0,0)); P(a_beq(2,1,8));
            P(a_addi(3,0,1)); P(a_addi(4,0,2)); P(a_addi(5,0,3));
            run_program;

            begin_prog("branch types");
            P(a_addi(1,0,-1)); P(a_addi(2,0,1));
            for (k = 0; k < 6; k = k + 1) begin
                case (k)
                    0: begin P(a_beq(1,2,8));  P(a_addi(3,3,1)); P(a_beq(1,1,8));  P(a_addi(3,3,1)); end
                    1: begin P(a_bne(1,2,8));  P(a_addi(3,3,1)); P(a_bne(1,1,8));  P(a_addi(3,3,1)); end
                    2: begin P(a_blt(1,2,8));  P(a_addi(3,3,1)); P(a_blt(2,1,8));  P(a_addi(3,3,1)); end
                    3: begin P(a_bge(1,2,8));  P(a_addi(3,3,1)); P(a_bge(2,1,8));  P(a_addi(3,3,1)); end
                    4: begin P(a_bltu(1,2,8)); P(a_addi(3,3,1)); P(a_bltu(2,1,8)); P(a_addi(3,3,1)); end
                    default: begin P(a_bgeu(1,2,8)); P(a_addi(3,3,1)); P(a_bgeu(2,1,8)); P(a_addi(3,3,1)); end
                endcase
            end
            run_program;

            begin_prog("jumps");
            P(a_jal(1,8)); P(a_addi(9,0,99)); P(a_jal(2,4)); P(a_addi(4,0,24)); P(a_jalr(5,4,0));
            P(a_addi(6,0,66)); P(a_addi(7,0,7)); P(a_addi(4,0,40)); P(a_jalr(8,4,1)); P(a_addi(11,0,55)); P(a_addi(10,0,10));
            run_program;

            begin_prog("back to back redirects");
            P(a_addi(1,0,1)); P(a_beq(1,1,8)); P(a_addi(2,0,1)); P(a_beq(1,1,8)); P(a_addi(3,0,1));
            P(a_jal(0,8)); P(a_addi(4,0,1)); P(a_addi(5,0,5));
            run_program;

            begin_prog("x0 handling");
            P(a_addi(0,0,5)); P(a_add(1,0,0)); P(a_addi(2,0,3)); P(a_add(3,0,2)); P(a_lw(0,0,0)); P(a_add(4,0,2));
            run_program;

            begin_prog("custom ops");
            P(a_lui(1,32'h80000)); P(a_addi(2,0,-1)); P(a_sadd(3,1,2)); P(a_addi(4,0,1));
            P(a_lui(5,32'h80000)); P(a_addi(5,5,-1)); P(a_sadd(6,5,4)); P(a_cpop(7,6)); P(a_cpop(8,1));
            P(a_sw(6,0,0)); P(a_lw(9,0,0)); P(a_cpop(10,9)); P(a_sadd(11,9,9));
            run_program;

            begin_prog("illegal instructions");
            P(a_addi(1,0,1)); P(a_illegal(1'b0)); P(a_addi(2,1,1)); P(a_illegal(1'b0)); P(a_illegal(1'b0));
            P(enc_i(32'd0, 5'd0, 3'b000, 5'd1, 7'b0000011)); P(a_addi(3,2,1));
            run_program;

            begin_prog("loads and stores");
            P(a_addi(1,0,11)); P(a_addi(2,0,22)); P(a_sw(1,0,0)); P(a_sw(2,0,4)); P(a_lw(3,0,0)); P(a_lw(4,0,4));
            P(a_sw(3,0,8)); P(a_lw(5,0,8)); P(a_add(6,4,5)); P(a_sw(6,0,0)); P(a_lw(7,0,0)); P(a_lw(8,0,0)); P(a_add(9,7,8));
            run_program;

            begin_prog("two nops");
            P(a_nop(1'b0)); P(a_nop(1'b0));
            run_program;
        end
    endtask

    initial begin
        $dumpfile("sim/tb_riscv_core.vcd");
        $dumpvars(0, dut);
        $dumpvars(0, cyc, ev);
    end

    initial begin
        #200000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks = 0;
        failures = 0;
        progs_run = 0;
        agg_instr = 0;
        agg_cycles = 0;
        agg_stalls = 0;
        agg_redirects = 0;
        total_retired = 0;
        total_cycles = 0;
        seed = 32'hC0DE;
        cyc = 0;
        ev = 0;
        pname = "init";
        nprog = 0;
        rst_n = 1'b0;
        directed_programs;
        for (rn = 0; rn < 120; rn = rn + 1) begin
            pname = "random";
            gen_random(48);
            run_program;
        end
        $display("PERF random programs: instructions=%0d cycles=%0d cpi_x1000=%0d load_use_stalls=%0d redirects=%0d",
                 agg_instr, agg_cycles, (agg_cycles * 1000) / agg_instr, agg_stalls, agg_redirects);
        $display("[tb_riscv_core] programs=%0d instructions=%0d reference_cycles=%0d checks=%0d failures=%0d",
                 progs_run, total_retired, total_cycles, checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
