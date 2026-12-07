`timescale 1ns/1ps

module tb_hazard_detection_unit;

    reg        id_valid;
    reg  [4:0] id_rs1;
    reg  [4:0] id_rs2;
    reg        id_uses_rs1;
    reg        id_uses_rs2;
    reg        id_ex_valid;
    reg        id_ex_mem_read;
    reg  [4:0] id_ex_rd;
    reg        redirect_taken;
    wire       load_use_hazard;
    wire       load_use_stall;
    wire       flush_if_id;
    wire       flush_id_ex;

    reg  [31:0] instr;
    reg         instr_valid;
    wire [3:0]  dec_alu_op;
    wire [1:0]  dec_op_a_sel;
    wire        dec_op_b_sel;
    wire [2:0]  dec_imm_sel;
    wire [1:0]  dec_res_sel;
    wire        dec_custom_sel;
    wire        dec_reg_write;
    wire        dec_mem_read;
    wire        dec_mem_write;
    wire        dec_mem_to_reg;
    wire        dec_branch;
    wire        dec_jump;
    wire        dec_jalr;
    wire        dec_uses_rs1;
    wire        dec_uses_rs2;
    wire        dec_valid;
    wire        dec_illegal;
    wire        ctx_hazard;
    wire        ctx_stall;
    wire        ctx_flush_if_id;
    wire        ctx_flush_id_ex;

    integer checks;
    integer failures;
    integer directed_checks;
    integer context_checks;
    integer exhaustive_checks;
    integer random_checks;
    integer seed;
    integer idx;
    integer n;

    reg [8*16-1:0] tname;
    reg [31:0]     r0;
    reg [31:0]     r1;

    hazard_detection_unit dut (
        .id_valid(id_valid),
        .id_rs1(id_rs1),
        .id_rs2(id_rs2),
        .id_uses_rs1(id_uses_rs1),
        .id_uses_rs2(id_uses_rs2),
        .id_ex_valid(id_ex_valid),
        .id_ex_mem_read(id_ex_mem_read),
        .id_ex_rd(id_ex_rd),
        .redirect_taken(redirect_taken),
        .load_use_hazard(load_use_hazard),
        .load_use_stall(load_use_stall),
        .flush_if_id(flush_if_id),
        .flush_id_ex(flush_id_ex)
    );

    decoder dec (
        .instr(instr),
        .instr_valid(instr_valid),
        .alu_op(dec_alu_op),
        .op_a_sel(dec_op_a_sel),
        .op_b_sel(dec_op_b_sel),
        .imm_sel(dec_imm_sel),
        .res_sel(dec_res_sel),
        .custom_sel(dec_custom_sel),
        .reg_write(dec_reg_write),
        .mem_read(dec_mem_read),
        .mem_write(dec_mem_write),
        .mem_to_reg(dec_mem_to_reg),
        .branch(dec_branch),
        .jump(dec_jump),
        .jalr(dec_jalr),
        .uses_rs1(dec_uses_rs1),
        .uses_rs2(dec_uses_rs2),
        .valid(dec_valid),
        .illegal(dec_illegal)
    );

    hazard_detection_unit dut_ctx (
        .id_valid(dec_valid),
        .id_rs1(instr[19:15]),
        .id_rs2(instr[24:20]),
        .id_uses_rs1(dec_uses_rs1),
        .id_uses_rs2(dec_uses_rs2),
        .id_ex_valid(1'b1),
        .id_ex_mem_read(1'b1),
        .id_ex_rd(5'd5),
        .redirect_taken(1'b0),
        .load_use_hazard(ctx_hazard),
        .load_use_stall(ctx_stall),
        .flush_if_id(ctx_flush_if_id),
        .flush_id_ex(ctx_flush_id_ex)
    );

    function [3:0] ref_out;
        input       idv;
        input [4:0] rs1;
        input [4:0] rs2;
        input       u1;
        input       u2;
        input       exv;
        input       exmr;
        input [4:0] exrd;
        input       redir;
        reg         hit1;
        reg         hit2;
        reg         hz;
        begin
            hit1 = u1 && (rs1 == exrd);
            hit2 = u2 && (rs2 == exrd);
            hz   = idv && exv && exmr && (exrd != 5'd0) && (hit1 || hit2);
            ref_out = {hz, hz && !redir, redir, redir};
        end
    endfunction

    function [31:0] rr;
        input [4:0] rs2;
        input [4:0] rs1;
        input [6:0] f7;
        input [2:0] f3;
        input [6:0] opc;
        begin
            rr = {f7, rs2, rs1, f3, 5'd3, opc};
        end
    endfunction

    function [31:0] ii;
        input [11:0] imm12;
        input [4:0]  rs1;
        input [2:0]  f3;
        input [6:0]  opc;
        begin
            ii = {imm12, rs1, f3, 5'd3, opc};
        end
    endfunction

    task chk;
        input [8*16-1:0] sname;
        input            got;
        input            want;
        begin
            checks = checks + 1;
            if (got !== want) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s signal=%0s expected=%b got=%b | id_valid=%b rs1=%0d rs2=%0d uses=%b%b id_ex{v=%b mr=%b rd=%0d} redirect=%b",
                             tname, sname, want, got, id_valid, id_rs1, id_rs2, id_uses_rs1, id_uses_rs2,
                             id_ex_valid, id_ex_mem_read, id_ex_rd, redirect_taken);
            end
        end
    endtask

    task run_case;
        input [8*16-1:0] name;
        input            idv;
        input [4:0]      rs1;
        input [4:0]      rs2;
        input            u1;
        input            u2;
        input            exv;
        input            exmr;
        input [4:0]      exrd;
        input            redir;
        input            want_hz;
        input            want_stall;
        begin
            tname          = name;
            id_valid       = idv;
            id_rs1         = rs1;
            id_rs2         = rs2;
            id_uses_rs1    = u1;
            id_uses_rs2    = u2;
            id_ex_valid    = exv;
            id_ex_mem_read = exmr;
            id_ex_rd       = exrd;
            redirect_taken = redir;
            #1;
            chk("load_use_hazard", load_use_hazard, want_hz);
            chk("load_use_stall", load_use_stall, want_stall);
            chk("flush_if_id",     flush_if_id,     redir);
            chk("flush_id_ex",     flush_id_ex,     redir);
        end
    endtask

    task run_model;
        input       idv;
        input [4:0] rs1;
        input [4:0] rs2;
        input       u1;
        input       u2;
        input       exv;
        input       exmr;
        input [4:0] exrd;
        input       redir;
        reg   [3:0] want;
        begin
            want = ref_out(idv, rs1, rs2, u1, u2, exv, exmr, exrd, redir);
            run_case("model", idv, rs1, rs2, u1, u2, exv, exmr, exrd, redir, want[3], want[2]);
        end
    endtask

    task run_ctx;
        input [8*16-1:0] name;
        input [31:0]     word;
        input            vin;
        input            want_hz;
        begin
            tname       = name;
            instr       = word;
            instr_valid = vin;
            #1;
            checks = checks + 1;
            if (ctx_hazard !== want_hz) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s signal=load_use_hazard expected=%b got=%b | instr=%h instr_valid=%b dec{valid=%b uses_rs1=%b uses_rs2=%b} rs1=%0d rs2=%0d load_rd=5",
                             tname, want_hz, ctx_hazard, word, vin, dec_valid, dec_uses_rs1, dec_uses_rs2,
                             word[19:15], word[24:20]);
            end
            checks = checks + 1;
            if (ctx_stall !== want_hz) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s signal=load_use_stall expected=%b got=%b | instr=%h instr_valid=%b dec{valid=%b uses_rs1=%b uses_rs2=%b} rs1=%0d rs2=%0d load_rd=5",
                             tname, want_hz, ctx_stall, word, vin, dec_valid, dec_uses_rs1, dec_uses_rs2,
                             word[19:15], word[24:20]);
            end
        end
    endtask

    initial begin
        $dumpfile("sim/tb_hazard_detection_unit.vcd");
        $dumpvars(0, tb_hazard_detection_unit);
    end

    initial begin
        #100000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks         = 0;
        failures       = 0;
        seed           = 32'h4A2A;
        tname          = "init";
        id_valid       = 1'b0;
        id_rs1         = 5'd0;
        id_rs2         = 5'd0;
        id_uses_rs1    = 1'b0;
        id_uses_rs2    = 1'b0;
        id_ex_valid    = 1'b0;
        id_ex_mem_read = 1'b0;
        id_ex_rd       = 5'd0;
        redirect_taken = 1'b0;
        instr          = 32'd0;
        instr_valid    = 1'b0;
        #5;

        run_case("NO_HAZARD",        1'b1, 5'd1, 5'd2, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("RS1_HAZARD",       1'b1, 5'd5, 5'd2, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("RS2_HAZARD",       1'b1, 5'd1, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("BOTH_MATCH",       1'b1, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("LOAD_RD_X0",       1'b1, 5'd0, 5'd0, 1'b1, 1'b1, 1'b1, 1'b1, 5'd0, 1'b0, 1'b0, 1'b0);
        run_case("LOAD_RD_X0_RS2",   1'b1, 5'd1, 5'd0, 1'b1, 1'b1, 1'b1, 1'b1, 5'd0, 1'b0, 1'b0, 1'b0);
        run_case("EX_INVALID",       1'b1, 5'd5, 5'd5, 1'b1, 1'b1, 1'b0, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("EX_NOT_LOAD",      1'b1, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 1'b0, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("ID_INVALID",       1'b0, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("USES_NEITHER",     1'b1, 5'd5, 5'd5, 1'b0, 1'b0, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("RS1_ONLY_HIT",     1'b1, 5'd5, 5'd2, 1'b1, 1'b0, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("RS1_ONLY_RS2_EQ",  1'b1, 5'd1, 5'd5, 1'b1, 1'b0, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("RS2_ONLY_HIT",     1'b1, 5'd1, 5'd5, 1'b0, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("RS2_ONLY_RS1_EQ",  1'b1, 5'd5, 5'd2, 1'b0, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("BOTH_USED_RS1",    1'b1, 5'd5, 5'd2, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("BOTH_USED_RS2",    1'b1, 5'd1, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("EQUAL_SRC_HIT",    1'b1, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("EQUAL_SRC_MISS",   1'b1, 5'd3, 5'd3, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("NONMATCH_FAR",     1'b1, 5'd1, 5'd2, 1'b1, 1'b1, 1'b1, 1'b1, 5'd31, 1'b0, 1'b0, 1'b0);
        run_case("HIGH_REG_HIT",     1'b1, 5'd1, 5'd31, 1'b1, 1'b1, 1'b1, 1'b1, 5'd31, 1'b0, 1'b1, 1'b1);
        run_case("X0_SRC_VS_LOAD",   1'b1, 5'd0, 5'd0, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);
        run_case("ONE_BIT_OFF",      1'b1, 5'd4, 5'd7, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b0, 1'b0);

        run_case("REDIR_ONLY",       1'b1, 5'd1, 5'd2, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b1, 1'b0, 1'b0);
        run_case("REDIR_AND_HZ_RS1", 1'b1, 5'd5, 5'd2, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b1, 1'b1, 1'b0);
        run_case("REDIR_AND_HZ_RS2", 1'b1, 5'd1, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b1, 1'b1, 1'b0);
        run_case("HZ_NO_REDIR",      1'b1, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b0, 1'b1, 1'b1);
        run_case("REDIR_ID_INVALID", 1'b0, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 1'b1, 5'd5, 1'b1, 1'b0, 1'b0);
        run_case("NEITHER",          1'b1, 5'd1, 5'd2, 1'b1, 1'b1, 1'b0, 1'b0, 5'd0, 1'b0, 1'b0, 1'b0);

        directed_checks = checks;

        run_ctx("ADD_RS1",        rr(5'd1, 5'd5, 7'h00, 3'b000, 7'b0110011), 1'b1, 1'b1);
        run_ctx("ADD_RS2",        rr(5'd5, 5'd1, 7'h00, 3'b000, 7'b0110011), 1'b1, 1'b1);
        run_ctx("ADD_BOTH",       rr(5'd5, 5'd5, 7'h00, 3'b000, 7'b0110011), 1'b1, 1'b1);
        run_ctx("ADD_NONE",       rr(5'd2, 5'd1, 7'h00, 3'b000, 7'b0110011), 1'b1, 1'b0);
        run_ctx("SUB_RS2",        rr(5'd5, 5'd1, 7'h20, 3'b000, 7'b0110011), 1'b1, 1'b1);
        run_ctx("SLL_RS1",        rr(5'd2, 5'd5, 7'h00, 3'b001, 7'b0110011), 1'b1, 1'b1);
        run_ctx("ADDI_RS1",       ii(12'd9, 5'd5, 3'b000, 7'b0010011),       1'b1, 1'b1);
        run_ctx("ADDI_IMM_EQ",    ii(12'd5, 5'd1, 3'b000, 7'b0010011),       1'b1, 1'b0);
        run_ctx("ADDI_BOTH_EQ",   ii(12'd5, 5'd5, 3'b000, 7'b0010011),       1'b1, 1'b1);
        run_ctx("SLLI_RS1",       ii({7'h00, 5'd3}, 5'd5, 3'b001, 7'b0010011), 1'b1, 1'b1);
        run_ctx("SLLI_IMM_EQ",    ii({7'h00, 5'd5}, 5'd1, 3'b001, 7'b0010011), 1'b1, 1'b0);
        run_ctx("LW_RS1",         ii(12'd0, 5'd5, 3'b010, 7'b0000011),       1'b1, 1'b1);
        run_ctx("LW_IMM_EQ",      ii(12'd5, 5'd1, 3'b010, 7'b0000011),       1'b1, 1'b0);
        run_ctx("SW_RS1",         {7'd0, 5'd1, 5'd5, 3'b010, 5'd0, 7'b0100011}, 1'b1, 1'b1);
        run_ctx("SW_RS2_DATA",    {7'd0, 5'd5, 5'd1, 3'b010, 5'd0, 7'b0100011}, 1'b1, 1'b1);
        run_ctx("SW_NONE",        {7'd0, 5'd1, 5'd2, 3'b010, 5'd0, 7'b0100011}, 1'b1, 1'b0);
        run_ctx("BEQ_RS1",        {7'd0, 5'd1, 5'd5, 3'b000, 5'd8, 7'b1100011}, 1'b1, 1'b1);
        run_ctx("BEQ_RS2",        {7'd0, 5'd5, 5'd1, 3'b000, 5'd8, 7'b1100011}, 1'b1, 1'b1);
        run_ctx("BEQ_NONE",       {7'd0, 5'd1, 5'd2, 3'b000, 5'd8, 7'b1100011}, 1'b1, 1'b0);
        run_ctx("BGEU_RS2",       {7'd0, 5'd5, 5'd1, 3'b111, 5'd8, 7'b1100011}, 1'b1, 1'b1);
        run_ctx("JALR_RS1",       ii(12'd0, 5'd5, 3'b000, 7'b1100111),       1'b1, 1'b1);
        run_ctx("JALR_IMM_EQ",    ii(12'd5, 5'd1, 3'b000, 7'b1100111),       1'b1, 1'b0);
        run_ctx("LUI_FIELDS_EQ",  {20'h00528, 5'd3, 7'b0110111},             1'b1, 1'b0);
        run_ctx("AUIPC_FIELDS_EQ", {20'h00528, 5'd3, 7'b0010111},            1'b1, 1'b0);
        run_ctx("JAL_FIELDS_EQ",  {7'd0, 5'd5, 5'd5, 3'b000, 5'd3, 7'b1101111}, 1'b1, 1'b0);
        run_ctx("CPOP_RS1",       {7'h00, 5'd0, 5'd5, 3'b001, 5'd3, 7'b0001011}, 1'b1, 1'b1);
        run_ctx("CPOP_NONE",      {7'h00, 5'd0, 5'd1, 3'b001, 5'd3, 7'b0001011}, 1'b1, 1'b0);
        run_ctx("SADD_RS1",       {7'h00, 5'd1, 5'd5, 3'b000, 5'd3, 7'b0001011}, 1'b1, 1'b1);
        run_ctx("SADD_RS2",       {7'h00, 5'd5, 5'd1, 3'b000, 5'd3, 7'b0001011}, 1'b1, 1'b1);
        run_ctx("SADD_NONE",      {7'h00, 5'd2, 5'd1, 3'b000, 5'd3, 7'b0001011}, 1'b1, 1'b0);
        run_ctx("FENCE_RS1_EQ",   ii(12'd0, 5'd5, 3'b000, 7'b0001111),       1'b1, 1'b0);
        run_ctx("ECALL",          32'h00000073,                              1'b1, 1'b0);
        run_ctx("ILL_LB_RS1_EQ",  ii(12'd0, 5'd5, 3'b000, 7'b0000011),       1'b1, 1'b0);
        run_ctx("ILL_SB_BOTH_EQ", {7'd0, 5'd5, 5'd5, 3'b000, 5'd0, 7'b0100011}, 1'b1, 1'b0);
        run_ctx("ILL_MUL_BOTH_EQ", rr(5'd5, 5'd5, 7'h01, 3'b000, 7'b0110011), 1'b1, 1'b0);
        run_ctx("ILL_CSRRW_RS1",  ii(12'h300, 5'd5, 3'b001, 7'b1110011),     1'b1, 1'b0);
        run_ctx("ILL_CPOP_RS2",   {7'h00, 5'd5, 5'd1, 3'b001, 5'd3, 7'b0001011}, 1'b1, 1'b0);
        run_ctx("BUBBLE_ADD",     rr(5'd5, 5'd5, 7'h00, 3'b000, 7'b0110011), 1'b0, 1'b0);
        run_ctx("BUBBLE_SW",      {7'd0, 5'd5, 5'd5, 3'b010, 5'd0, 7'b0100011}, 1'b0, 1'b0);

        context_checks = checks - directed_checks;
        $dumpoff;

        for (idx = 0; idx < 4096; idx = idx + 1)
            run_model(idx[0], {3'd0, idx[2:1]}, {3'd0, idx[4:3]}, idx[5], idx[6],
                      idx[7], idx[8], {3'd0, idx[10:9]}, idx[11]);

        exhaustive_checks = checks - directed_checks - context_checks;

        for (n = 0; n < 20000; n = n + 1) begin
            r0 = $random(seed);
            r1 = $random(seed);
            run_model(r1[0] | r1[1],
                      r0[7]  ? r0[4:0]  : {2'd0, r0[2:0]},
                      r0[15] ? r0[12:8] : {2'd0, r0[10:8]},
                      r1[2] | r1[3],
                      r1[4] | r1[5],
                      r1[6] | r1[7],
                      r1[8] | r1[9],
                      r0[23] ? r0[20:16] : {2'd0, r0[18:16]},
                      r1[10] & r1[11]);
        end

        random_checks = checks - directed_checks - context_checks - exhaustive_checks;

        $display("[tb_hazard_detection_unit] directed_checks=%0d context_checks=%0d exhaustive_checks=%0d random_checks=%0d",
                 directed_checks, context_checks, exhaustive_checks, random_checks);
        $display("[tb_hazard_detection_unit] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
