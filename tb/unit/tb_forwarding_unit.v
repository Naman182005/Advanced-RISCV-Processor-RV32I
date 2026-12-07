`timescale 1ns/1ps

module tb_forwarding_unit;

    reg  [4:0] id_ex_rs1;
    reg  [4:0] id_ex_rs2;
    reg        id_ex_uses_rs1;
    reg        id_ex_uses_rs2;
    reg  [4:0] ex_mem_rd;
    reg        ex_mem_reg_write;
    reg        ex_mem_valid;
    reg        ex_mem_mem_read;
    reg  [4:0] mem_wb_rd;
    reg        mem_wb_reg_write;
    reg        mem_wb_valid;
    wire [1:0] fwd_a_sel;
    wire [1:0] fwd_b_sel;

    integer checks;
    integer failures;
    integer directed_checks;
    integer exhaustive_checks;
    integer random_checks;
    integer seed;
    integer idx;
    integer n;

    reg [8*16-1:0] tname;
    reg [31:0]     r0;
    reg [31:0]     r1;

    forwarding_unit dut (
        .id_ex_rs1(id_ex_rs1),
        .id_ex_rs2(id_ex_rs2),
        .id_ex_uses_rs1(id_ex_uses_rs1),
        .id_ex_uses_rs2(id_ex_uses_rs2),
        .ex_mem_rd(ex_mem_rd),
        .ex_mem_reg_write(ex_mem_reg_write),
        .ex_mem_valid(ex_mem_valid),
        .ex_mem_mem_read(ex_mem_mem_read),
        .mem_wb_rd(mem_wb_rd),
        .mem_wb_reg_write(mem_wb_reg_write),
        .mem_wb_valid(mem_wb_valid),
        .fwd_a_sel(fwd_a_sel),
        .fwd_b_sel(fwd_b_sel)
    );

    function [1:0] ref_sel;
        input [4:0] src;
        input       used;
        input [4:0] emrd;
        input       emrw;
        input       emv;
        input       emmr;
        input [4:0] mwrd;
        input       mwrw;
        input       mwv;
        reg         em_hit;
        reg         mw_hit;
        begin
            em_hit = used && emv && emrw && !emmr && (emrd != 5'd0) && (emrd == src);
            mw_hit = used && mwv && mwrw && (mwrd != 5'd0) && (mwrd == src);
            if (em_hit)
                ref_sel = 2'b01;
            else if (mw_hit)
                ref_sel = 2'b10;
            else
                ref_sel = 2'b00;
        end
    endfunction

    task chk;
        input [8*10-1:0] sname;
        input [1:0]      got;
        input [1:0]      want;
        begin
            checks = checks + 1;
            if (got !== want) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s signal=%0s expected=%b got=%b | rs1=%0d rs2=%0d uses=%b%b ex_mem{rd=%0d rw=%b v=%b mr=%b} mem_wb{rd=%0d rw=%b v=%b}",
                             tname, sname, want, got, id_ex_rs1, id_ex_rs2, id_ex_uses_rs1, id_ex_uses_rs2,
                             ex_mem_rd, ex_mem_reg_write, ex_mem_valid, ex_mem_mem_read,
                             mem_wb_rd, mem_wb_reg_write, mem_wb_valid);
            end
        end
    endtask

    task run_case;
        input [8*16-1:0] name;
        input [4:0] rs1;
        input [4:0] rs2;
        input       u1;
        input       u2;
        input [4:0] emrd;
        input       emrw;
        input       emv;
        input       emmr;
        input [4:0] mwrd;
        input       mwrw;
        input       mwv;
        input [1:0] want_a;
        input [1:0] want_b;
        begin
            tname            = name;
            id_ex_rs1        = rs1;
            id_ex_rs2        = rs2;
            id_ex_uses_rs1   = u1;
            id_ex_uses_rs2   = u2;
            ex_mem_rd        = emrd;
            ex_mem_reg_write = emrw;
            ex_mem_valid     = emv;
            ex_mem_mem_read  = emmr;
            mem_wb_rd        = mwrd;
            mem_wb_reg_write = mwrw;
            mem_wb_valid     = mwv;
            #1;
            chk("fwd_a_sel", fwd_a_sel, want_a);
            chk("fwd_b_sel", fwd_b_sel, want_b);
        end
    endtask

    task run_model;
        input [4:0] rs1;
        input [4:0] rs2;
        input       u1;
        input       u2;
        input [4:0] emrd;
        input       emrw;
        input       emv;
        input       emmr;
        input [4:0] mwrd;
        input       mwrw;
        input       mwv;
        begin
            run_case("model", rs1, rs2, u1, u2, emrd, emrw, emv, emmr, mwrd, mwrw, mwv,
                     ref_sel(rs1, u1, emrd, emrw, emv, emmr, mwrd, mwrw, mwv),
                     ref_sel(rs2, u2, emrd, emrw, emv, emmr, mwrd, mwrw, mwv));
        end
    endtask

    initial begin
        $dumpfile("sim/tb_forwarding_unit.vcd");
        $dumpvars(0, tb_forwarding_unit);
    end

    initial begin
        #100000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks   = 0;
        failures = 0;
        seed     = 32'h0F0D;
        tname    = "init";
        id_ex_rs1        = 5'd0;
        id_ex_rs2        = 5'd0;
        id_ex_uses_rs1   = 1'b0;
        id_ex_uses_rs2   = 1'b0;
        ex_mem_rd        = 5'd0;
        ex_mem_reg_write = 1'b0;
        ex_mem_valid     = 1'b0;
        ex_mem_mem_read  = 1'b0;
        mem_wb_rd        = 5'd0;
        mem_wb_reg_write = 1'b0;
        mem_wb_valid     = 1'b0;
        #5;

        run_case("NO_FWD",          5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("RS1_EXMEM",       5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b01, 2'b00);
        run_case("RS2_EXMEM",       5'd1, 5'd2, 1'b1, 1'b1, 5'd2, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b01);
        run_case("BOTH_EXMEM",      5'd3, 5'd3, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b01, 2'b01);
        run_case("RS1_MEMWB",       5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b10, 2'b00);
        run_case("RS2_MEMWB",       5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 2'b00, 2'b10);
        run_case("BOTH_MEMWB",      5'd6, 5'd6, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd6, 1'b1, 1'b1, 2'b10, 2'b10);
        run_case("RS1_PRIORITY",    5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b01, 2'b00);
        run_case("RS2_PRIORITY",    5'd1, 5'd2, 1'b1, 1'b1, 5'd2, 1'b1, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 2'b00, 2'b01);
        run_case("BOTH_PRIORITY",   5'd5, 5'd5, 1'b1, 1'b1, 5'd5, 1'b1, 1'b1, 1'b0, 5'd5, 1'b1, 1'b1, 2'b01, 2'b01);
        run_case("SPLIT_A_EX_B_WB", 5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 2'b01, 2'b10);
        run_case("SPLIT_A_WB_B_EX", 5'd1, 5'd2, 1'b1, 1'b1, 5'd2, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b10, 2'b01);
        run_case("HIGH_REGS",       5'd31, 5'd30, 1'b1, 1'b1, 5'd31, 1'b1, 1'b1, 1'b0, 5'd30, 1'b1, 1'b1, 2'b01, 2'b10);

        run_case("EXMEM_LOAD_A",    5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 1'b1, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("EXMEM_LOAD_B",    5'd1, 5'd2, 1'b1, 1'b1, 5'd2, 1'b1, 1'b1, 1'b1, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("EXMEM_LOAD_BOTH", 5'd3, 5'd3, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b1, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("LOAD_FALLTHRU",   5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 2'b10, 2'b00);
        run_case("MEMWB_LD_IN_EX",  5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b1, 5'd1, 1'b1, 1'b1, 2'b10, 2'b00);
        run_case("MEMWB_LD_IN_EX_B", 5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b1, 5'd2, 1'b1, 1'b1, 2'b00, 2'b10);

        run_case("X0_EXMEM_A",      5'd0, 5'd2, 1'b1, 1'b1, 5'd0, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("X0_EXMEM_B",      5'd1, 5'd0, 1'b1, 1'b1, 5'd0, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("X0_MEMWB_A",      5'd0, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd0, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("X0_MEMWB_B",      5'd1, 5'd0, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd0, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("X0_BOTH_STAGES",  5'd0, 5'd0, 1'b1, 1'b1, 5'd0, 1'b1, 1'b1, 1'b0, 5'd0, 1'b1, 1'b1, 2'b00, 2'b00);

        run_case("EXMEM_NO_RW",     5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b0, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("EXMEM_NO_RW_B",   5'd1, 5'd2, 1'b1, 1'b1, 5'd2, 1'b0, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("MEMWB_NO_RW",     5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd1, 1'b0, 1'b1, 2'b00, 2'b00);
        run_case("MEMWB_NO_RW_B",   5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd2, 1'b0, 1'b1, 2'b00, 2'b00);
        run_case("EXMEM_NORW_MW_OK", 5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b0, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b10, 2'b00);
        run_case("NO_RW_ANYWHERE",  5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b0, 1'b1, 1'b0, 5'd2, 1'b0, 1'b1, 2'b00, 2'b00);

        run_case("EXMEM_INVALID",   5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b0, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("EXMEM_INVALID_B", 5'd1, 5'd2, 1'b1, 1'b1, 5'd2, 1'b1, 1'b0, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("MEMWB_INVALID",   5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b0, 2'b00, 2'b00);
        run_case("MEMWB_INVALID_B", 5'd1, 5'd2, 1'b1, 1'b1, 5'd3, 1'b1, 1'b1, 1'b0, 5'd2, 1'b1, 1'b0, 2'b00, 2'b00);
        run_case("EXMEM_INV_MW_OK", 5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b0, 1'b0, 5'd1, 1'b1, 1'b1, 2'b10, 2'b00);
        run_case("BOTH_INVALID",    5'd1, 5'd2, 1'b1, 1'b1, 5'd1, 1'b1, 1'b0, 1'b0, 5'd2, 1'b1, 1'b0, 2'b00, 2'b00);

        run_case("UNUSED_RS1",      5'd1, 5'd2, 1'b0, 1'b1, 5'd1, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("UNUSED_RS1_WB",   5'd1, 5'd2, 1'b0, 1'b1, 5'd4, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("UNUSED_RS2",      5'd1, 5'd2, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("UNUSED_RS2_WB",   5'd1, 5'd2, 1'b1, 1'b0, 5'd4, 1'b1, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 2'b00, 2'b00);
        run_case("UNUSED_RS1_USED2", 5'd1, 5'd2, 1'b0, 1'b1, 5'd1, 1'b1, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 2'b00, 2'b10);
        run_case("UNUSED_RS2_USED1", 5'd1, 5'd2, 1'b1, 1'b0, 5'd2, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b10, 2'b00);
        run_case("UNUSED_BOTH",     5'd1, 5'd1, 1'b0, 1'b0, 5'd1, 1'b1, 1'b1, 1'b0, 5'd1, 1'b1, 1'b1, 2'b00, 2'b00);

        directed_checks = checks;
        $dumpoff;

        for (idx = 0; idx < 32768; idx = idx + 1)
            run_model({3'd0, idx[1:0]}, {3'd0, idx[3:2]}, idx[4], idx[5],
                      {3'd0, idx[7:6]}, idx[8], idx[9], idx[10],
                      {3'd0, idx[12:11]}, idx[13], idx[14]);

        exhaustive_checks = checks - directed_checks;

        for (n = 0; n < 20000; n = n + 1) begin
            r0 = $random(seed);
            r1 = $random(seed);
            run_model(r0[7]  ? r0[4:0]   : {2'd0, r0[2:0]},
                      r0[15] ? r0[12:8]  : {2'd0, r0[10:8]},
                      r1[0] | r1[1],
                      r1[2] | r1[3],
                      r0[23] ? r0[20:16] : {2'd0, r0[18:16]},
                      r1[4] | r1[5],
                      r1[6] | r1[7],
                      r1[8] & r1[9],
                      r0[31] ? r0[28:24] : {2'd0, r0[26:24]},
                      r1[10] | r1[11],
                      r1[12] | r1[13]);
        end

        random_checks = checks - directed_checks - exhaustive_checks;

        $display("[tb_forwarding_unit] directed_checks=%0d exhaustive_checks=%0d random_checks=%0d",
                 directed_checks, exhaustive_checks, random_checks);
        $display("[tb_forwarding_unit] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
