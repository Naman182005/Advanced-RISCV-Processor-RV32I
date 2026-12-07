`timescale 1ns/1ps
`include "defs.vh"

module tb_hazard_monitor;

    reg        clk;
    reg        rst_n;
    reg        ex_valid;
    reg  [1:0] ex_fwd_a_sel;
    reg  [1:0] ex_fwd_b_sel;
    reg        ex_branch;
    reg        ex_jump;
    reg        ex_mispredict;
    reg        ex_mem_access;
    reg        mem_kill;
    wire       wb_data_hazard;
    wire [1:0] wb_fwd_exmem;
    wire [1:0] wb_fwd_memwb;
    wire       wb_branch;
    wire       wb_jump;
    wire       wb_branch_mispredict;
    wire       wb_branch_correct;
    wire       wb_flush;
    wire       wb_mem_access;

    hazard_monitor dut (
        .clk(clk), .rst_n(rst_n), .ex_valid(ex_valid), .ex_fwd_a_sel(ex_fwd_a_sel),
        .ex_fwd_b_sel(ex_fwd_b_sel), .ex_branch(ex_branch), .ex_jump(ex_jump),
        .ex_mispredict(ex_mispredict), .ex_mem_access(ex_mem_access), .mem_kill(mem_kill),
        .wb_data_hazard(wb_data_hazard), .wb_fwd_exmem(wb_fwd_exmem), .wb_fwd_memwb(wb_fwd_memwb),
        .wb_branch(wb_branch), .wb_jump(wb_jump), .wb_branch_mispredict(wb_branch_mispredict),
        .wb_branch_correct(wb_branch_correct), .wb_flush(wb_flush), .wb_mem_access(wb_mem_access)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "check.vh"

    integer i;
    integer seed;
    reg [31:0] rnd;
    reg [11:0] pipe0;
    reg [11:0] pipe1;
    reg [11:0] expected;
    wire [11:0] got = {wb_mem_access, wb_flush, wb_branch_correct, wb_branch_mispredict, wb_jump,
                       wb_branch, wb_fwd_memwb, wb_fwd_exmem, 1'b0, wb_data_hazard};

    initial begin
        checks = 0;
        failures = 0;
        seed = 5;
        mem_kill = 0;
        ex_valid = 0;
        ex_fwd_a_sel = 0;
        ex_fwd_b_sel = 0;
        ex_branch = 0;
        ex_jump = 0;
        ex_mispredict = 0;
        ex_mem_access = 0;
        pipe0 = 0;
        pipe1 = 0;
        rst_n = 1'b0;
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        for (i = 0; i < 2000; i = i + 1) begin
            rnd = $random(seed);
            ex_valid = rnd[0] | rnd[1];
            ex_fwd_a_sel = rnd[3:2] % 3;
            ex_fwd_b_sel = rnd[5:4] % 3;
            ex_branch = rnd[6];
            ex_jump = !rnd[6] && rnd[7];
            ex_mispredict = rnd[8] && rnd[9];
            ex_mem_access = rnd[10];
            mem_kill = (rnd[15:12] == 4'd0);
            expected = 12'd0;
            if (ex_valid) begin
                expected[0] = (ex_fwd_a_sel != `FWD_REGFILE) || (ex_fwd_b_sel != `FWD_REGFILE);
                expected[3:2] = (ex_fwd_a_sel == `FWD_EXMEM) + (ex_fwd_b_sel == `FWD_EXMEM);
                expected[5:4] = (ex_fwd_a_sel == `FWD_MEMWB) + (ex_fwd_b_sel == `FWD_MEMWB);
                expected[6] = ex_branch;
                expected[7] = ex_jump;
                expected[8] = ex_branch && ex_mispredict;
                expected[9] = ex_branch && !ex_mispredict;
                expected[10] = ex_mispredict;
                expected[11] = ex_mem_access;
            end
            @(negedge clk);

            pipe1 = mem_kill ? 12'd0 : pipe0;
            pipe0 = expected;
            check_eq("record at write-back", got, pipe1);
        end
        rst_n = 1'b0;
        #1;
        check_eq("reset clears records", got, 0);
        $display("[tb_hazard_monitor] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
