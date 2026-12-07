`timescale 1ns/1ps

module tb_low_power_activity;

    localparam PROGRAMS = 24;
    localparam LENGTH   = 96;

    reg clk;
    reg rst_n;

    wire [31:0] imem_addr_b, imem_rdata_b, dmem_addr_b, dmem_wdata_b, dmem_rdata_b, commit_wdata_b;
    wire [31:0] imem_addr_l, imem_rdata_l, dmem_addr_l, dmem_wdata_l, dmem_rdata_l, commit_wdata_l;
    wire        dmem_re_b, dmem_we_b, retire_b, illegal_b, commit_we_b;
    wire        dmem_re_l, dmem_we_l, retire_l, illegal_l, commit_we_l;
    wire [3:0]  dmem_be_b, dmem_be_l;
    wire [4:0]  commit_rd_b, commit_rd_l;
    wire [31:0] cyc_b, ret_b, stl_b, red_b, ill_b;
    wire [31:0] cyc_l, ret_l, stl_l, red_l, ill_l;

    riscv_core #(.LOW_POWER(0)) core_base (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr_b), .imem_rdata(imem_rdata_b),
        .dmem_addr(dmem_addr_b), .dmem_wdata(dmem_wdata_b), .dmem_re(dmem_re_b),
        .dmem_we(dmem_we_b), .dmem_be(dmem_be_b), .dmem_rdata(dmem_rdata_b),
        .retire(retire_b), .illegal_instr(illegal_b), .commit_reg_write(commit_we_b),
        .commit_rd(commit_rd_b), .commit_wdata(commit_wdata_b),
        .perf_cycles(cyc_b), .perf_instret(ret_b), .perf_load_use_stalls(stl_b),
        .perf_redirects(red_b), .perf_illegal(ill_b),
        .imem_rparity(1'b0), .dmem_rparity(1'b0), .dmem_wparity(), .fault_detected(), .fault_halted()
    );

    riscv_core #(.LOW_POWER(1)) core_lp (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr_l), .imem_rdata(imem_rdata_l),
        .dmem_addr(dmem_addr_l), .dmem_wdata(dmem_wdata_l), .dmem_re(dmem_re_l),
        .dmem_we(dmem_we_l), .dmem_be(dmem_be_l), .dmem_rdata(dmem_rdata_l),
        .retire(retire_l), .illegal_instr(illegal_l), .commit_reg_write(commit_we_l),
        .commit_rd(commit_rd_l), .commit_wdata(commit_wdata_l),
        .perf_cycles(cyc_l), .perf_instret(ret_l), .perf_load_use_stalls(stl_l),
        .perf_redirects(red_l), .perf_illegal(ill_l),
        .imem_rparity(1'b0), .dmem_rparity(1'b0), .dmem_wparity(), .fault_detected(), .fault_halted()
    );

    sim_imem #(.DEPTH(1024)) imem_base (.addr(imem_addr_b), .rdata(imem_rdata_b));
    sim_imem #(.DEPTH(1024)) imem_lp   (.addr(imem_addr_l), .rdata(imem_rdata_l));

    sim_dmem #(.DEPTH(1024)) dmem_base (
        .clk(clk), .addr(dmem_addr_b), .wdata(dmem_wdata_b), .re(dmem_re_b),
        .we(dmem_we_b), .be(dmem_be_b), .rdata(dmem_rdata_b)
    );
    sim_dmem #(.DEPTH(1024)) dmem_lp (
        .clk(clk), .addr(dmem_addr_l), .wdata(dmem_wdata_l), .re(dmem_re_l),
        .we(dmem_we_l), .be(dmem_be_l), .rdata(dmem_rdata_l)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "asm.vh"

    integer checks;
    integer failures;
    integer seed;
    integer prog_index;
    integer word_index;
    integer reg_index;
    integer cycle_index;
    integer skip_words;
    integer picked;
    reg [31:0] rr;
    reg [31:0] rs;
    reg [31:0] word;
    reg [4:0]  ra;
    reg [4:0]  rb;
    reg [4:0]  rc;
    reg [31:0] immr;

    reg [31:0] prev_alu_a_b, prev_alu_b_b, prev_cust_a_b, prev_cust_b_b, prev_br_a_b, prev_br_b_b;
    reg [31:0] prev_alu_a_l, prev_alu_b_l, prev_cust_a_l, prev_cust_b_l, prev_br_a_l, prev_br_b_l;
    reg [31:0] prev_res_b, prev_res_l;
    reg [31:0] prev_idex_b [0:3];
    reg [31:0] prev_idex_l [0:3];

    integer tog_alu_b, tog_alu_l;
    integer tog_cust_b, tog_cust_l;
    integer tog_br_b, tog_br_l;
    integer tog_res_b, tog_res_l;
    integer tog_idex_b, tog_idex_l;
    integer edges_clk, edges_rf_b, edges_rf_l, edges_idex_b, edges_idex_l;
    integer measuring;

    function integer toggles;
        input [31:0] before_value;
        input [31:0] after_value;
        reg [31:0] diff;
        integer j;
        integer c;
        begin
            diff = before_value ^ after_value;
            c = 0;
            for (j = 0; j < 32; j = j + 1)
                if (diff[j]) c = c + 1;
            toggles = c;
        end
    endfunction

    initial begin
        $dumpfile("sim/tb_low_power_activity.vcd");
        $dumpvars(0, core_base);
        $dumpvars(0, core_lp);
    end

    always @(negedge clk) begin
        if (measuring) begin
            tog_alu_b   = tog_alu_b  + toggles(prev_alu_a_b, core_base.alu_a_iso) + toggles(prev_alu_b_b, core_base.alu_b_iso);
            tog_alu_l   = tog_alu_l  + toggles(prev_alu_a_l, core_lp.alu_a_iso)   + toggles(prev_alu_b_l, core_lp.alu_b_iso);
            tog_cust_b  = tog_cust_b + toggles(prev_cust_a_b, core_base.custom_a_iso) + toggles(prev_cust_b_b, core_base.custom_b_iso);
            tog_cust_l  = tog_cust_l + toggles(prev_cust_a_l, core_lp.custom_a_iso)   + toggles(prev_cust_b_l, core_lp.custom_b_iso);
            tog_br_b    = tog_br_b   + toggles(prev_br_a_b, core_base.branch_a_iso) + toggles(prev_br_b_b, core_base.branch_b_iso);
            tog_br_l    = tog_br_l   + toggles(prev_br_a_l, core_lp.branch_a_iso)   + toggles(prev_br_b_l, core_lp.branch_b_iso);
            tog_res_b   = tog_res_b  + toggles(prev_res_b, core_base.ex_mem_result);
            tog_res_l   = tog_res_l  + toggles(prev_res_l, core_lp.ex_mem_result);
            tog_idex_b  = tog_idex_b + toggles(prev_idex_b[0], core_base.id_ex_pc) + toggles(prev_idex_b[1], core_base.id_ex_rs1_data)
                                     + toggles(prev_idex_b[2], core_base.id_ex_rs2_data) + toggles(prev_idex_b[3], core_base.id_ex_imm);
            tog_idex_l  = tog_idex_l + toggles(prev_idex_l[0], core_lp.id_ex_pc) + toggles(prev_idex_l[1], core_lp.id_ex_rs1_data)
                                     + toggles(prev_idex_l[2], core_lp.id_ex_rs2_data) + toggles(prev_idex_l[3], core_lp.id_ex_imm);
        end
        prev_alu_a_b = core_base.alu_a_iso;  prev_alu_b_b = core_base.alu_b_iso;
        prev_alu_a_l = core_lp.alu_a_iso;    prev_alu_b_l = core_lp.alu_b_iso;
        prev_cust_a_b = core_base.custom_a_iso; prev_cust_b_b = core_base.custom_b_iso;
        prev_cust_a_l = core_lp.custom_a_iso;   prev_cust_b_l = core_lp.custom_b_iso;
        prev_br_a_b = core_base.branch_a_iso;   prev_br_b_b = core_base.branch_b_iso;
        prev_br_a_l = core_lp.branch_a_iso;     prev_br_b_l = core_lp.branch_b_iso;
        prev_res_b = core_base.ex_mem_result;   prev_res_l = core_lp.ex_mem_result;
        prev_idex_b[0] = core_base.id_ex_pc;  prev_idex_b[1] = core_base.id_ex_rs1_data;
        prev_idex_b[2] = core_base.id_ex_rs2_data; prev_idex_b[3] = core_base.id_ex_imm;
        prev_idex_l[0] = core_lp.id_ex_pc;    prev_idex_l[1] = core_lp.id_ex_rs1_data;
        prev_idex_l[2] = core_lp.id_ex_rs2_data;   prev_idex_l[3] = core_lp.id_ex_imm;
    end

    always @(posedge clk) begin
        if (measuring) begin
            edges_clk = edges_clk + 1;
        end
    end

    always @(posedge core_base.clk_regfile)   if (measuring) edges_rf_b   = edges_rf_b + 1;
    always @(posedge core_lp.clk_regfile)     if (measuring) edges_rf_l   = edges_rf_l + 1;
    always @(posedge core_base.clk_id_ex_data) if (measuring) edges_idex_b = edges_idex_b + 1;
    always @(posedge core_lp.clk_id_ex_data)   if (measuring) edges_idex_l = edges_idex_l + 1;

    task chk_equal;
        input [8*24-1:0] what;
        input [31:0] a;
        input [31:0] b;
        begin
            checks = checks + 1;
            if (a !== b) begin
                failures = failures + 1;
                if (failures <= 60)
                    $display("FAIL program=%0d cycle=%0d %0s baseline=%h low_power=%h", prog_index, cycle_index, what, a, b);
            end
        end
    endtask

    task compare_cores;
        begin
            chk_equal("imem_addr", imem_addr_b, imem_addr_l);
            chk_equal("retire", {31'd0, retire_b}, {31'd0, retire_l});
            chk_equal("illegal_instr", {31'd0, illegal_b}, {31'd0, illegal_l});
            chk_equal("commit_reg_write", {31'd0, commit_we_b}, {31'd0, commit_we_l});
            if (commit_we_b === 1'b1 && commit_we_l === 1'b1) begin
                chk_equal("commit_rd", {27'd0, commit_rd_b}, {27'd0, commit_rd_l});
                chk_equal("commit_wdata", commit_wdata_b, commit_wdata_l);
            end
            chk_equal("dmem_we", {31'd0, dmem_we_b}, {31'd0, dmem_we_l});
            chk_equal("dmem_re", {31'd0, dmem_re_b}, {31'd0, dmem_re_l});
            if (dmem_we_b === 1'b1 && dmem_we_l === 1'b1) begin
                chk_equal("store addr", dmem_addr_b, dmem_addr_l);
                chk_equal("store data", dmem_wdata_b, dmem_wdata_l);
            end
            chk_equal("perf cycles", cyc_b, cyc_l);
            chk_equal("perf instret", ret_b, ret_l);
            chk_equal("perf stalls", stl_b, stl_l);
            chk_equal("perf redirects", red_b, red_l);
            chk_equal("perf illegal", ill_b, ill_l);
        end
    endtask

    task compare_final_state;
        begin
            for (reg_index = 1; reg_index < 32; reg_index = reg_index + 1)
                chk_equal("final register", core_base.u_regfile.regs[reg_index], core_lp.u_regfile.regs[reg_index]);
            for (word_index = 0; word_index < 64; word_index = word_index + 1)
                chk_equal("final memory", dmem_base.mem[word_index], dmem_lp.mem[word_index]);
        end
    endtask

    task load_word;
        input [31:0] index;
        input [31:0] value;
        begin
            imem_base.mem[index] = value;
            imem_lp.mem[index]   = value;
        end
    endtask

    task build_program;
        integer i;
        begin
            for (i = 0; i < 1024; i = i + 1)
                load_word(i, 32'h00000013);
            for (i = 0; i < LENGTH; i = i + 1) begin
                rr = $random(seed);
                rs = $random(seed);
                ra = 1 + (rs[3:0] % 6);
                rb = rs[7:4] % 7;
                rc = rs[11:8] % 7;
                immr = $random(seed);
                skip_words = 1 + (rr[15:8] % 3);
                if (i + skip_words > LENGTH) skip_words = LENGTH - i;
                picked = rr[7:0] % 20;
                case (picked)
                    0, 1, 2: word = a_addi(ra, rb, immr);
                    3, 4:    word = a_add(ra, rb, rc);
                    5:       word = a_sub(ra, rb, rc);
                    6:       word = a_xor(ra, rb, rc);
                    7:       word = a_sll(ra, rb, rc);
                    8:       word = a_sadd(ra, rb, rc);
                    9:       word = a_cpop(ra, rb);
                    10, 11:  word = a_lw(ra, 5'd0, {26'd0, immr[3:0], 2'b00});
                    12, 13:  word = a_sw(rb, 5'd0, {26'd0, immr[3:0], 2'b00});
                    14:      word = a_beq(rb, rc, skip_words * 4);
                    15:      word = a_bne(rb, rc, skip_words * 4);
                    16:      word = a_blt(rb, rc, skip_words * 4);
                    17:      word = a_lui(ra, immr[19:0]);
                    18:      word = a_slt(ra, rb, rc);
                    default: word = a_nop(1'b0);
                endcase
                load_word(i, word);
            end
        end
    endtask

    task reset_cores;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            for (word_index = 0; word_index < 1024; word_index = word_index + 1) begin
                dmem_base.mem[word_index] = 32'd0;
                dmem_lp.mem[word_index]   = 32'd0;
            end
            for (reg_index = 1; reg_index < 32; reg_index = reg_index + 1) begin
                core_base.u_regfile.regs[reg_index] = 32'd0;
                core_lp.u_regfile.regs[reg_index]   = 32'd0;
            end
            repeat (3) @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    task percent_report;
        input [8*24-1:0] label;
        input [31:0] base_value;
        input [31:0] lp_value;
        integer permille;
        integer base_signed;
        integer lp_signed;
        begin
            base_signed = base_value;
            lp_signed = lp_value;
            if (base_signed > 0)
                permille = ((base_signed - lp_signed) * 1000) / base_signed;
            else
                permille = 0;
            $display("ACTIVITY %0s baseline=%0d low_power=%0d reduction_permille=%0d", label, base_value, lp_value, permille);
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        seed = 32'h10E7;
        measuring = 0;
        tog_alu_b = 0; tog_alu_l = 0; tog_cust_b = 0; tog_cust_l = 0;
        tog_br_b = 0; tog_br_l = 0; tog_res_b = 0; tog_res_l = 0;
        tog_idex_b = 0; tog_idex_l = 0;
        edges_clk = 0; edges_rf_b = 0; edges_rf_l = 0; edges_idex_b = 0; edges_idex_l = 0;
        prog_index = 0;
        cycle_index = 0;
        rst_n = 1'b0;

        for (prog_index = 0; prog_index < PROGRAMS; prog_index = prog_index + 1) begin
            build_program;
            reset_cores;
            measuring = 1;
            for (cycle_index = 0; cycle_index < 3 * LENGTH; cycle_index = cycle_index + 1) begin
                @(negedge clk);
                if (core_base.rst_sync_n === 1'b1 && core_lp.rst_sync_n === 1'b1)
                    compare_cores;
            end
            measuring = 0;
            @(negedge clk);
            compare_final_state;
        end

        percent_report("alu operand toggles", tog_alu_b, tog_alu_l);
        percent_report("custom operand toggles", tog_cust_b, tog_cust_l);
        percent_report("branch operand toggles", tog_br_b, tog_br_l);
        percent_report("id_ex data toggles", tog_idex_b, tog_idex_l);
        percent_report("ex_mem result toggles", tog_res_b, tog_res_l);
        percent_report("regfile clock edges", edges_rf_b, edges_rf_l);
        percent_report("id_ex data clock edges", edges_idex_b, edges_idex_l);
        $display("ACTIVITY reference clock edges=%0d", edges_clk);

        checks = checks + 2;
        if (edges_rf_l > edges_rf_b) begin
            failures = failures + 1;
            $display("FAIL gated register file clock has more edges than the ungated clock");
        end
        if (edges_idex_l > edges_idex_b) begin
            failures = failures + 1;
            $display("FAIL gated id_ex data clock has more edges than the ungated clock");
        end

        $display("[tb_low_power_activity] programs=%0d checks=%0d failures=%0d", PROGRAMS, checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #200000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

endmodule
