`timescale 1ns/1ps

module tb_branch_predictor;

    reg         clk;
    reg         rst_n;
    reg         enable;
    reg  [31:0] if_pc;
    reg         stall;
    reg         flush;
    reg         ex_valid;
    reg         ex_branch;
    reg         ex_jump;
    reg         ex_taken;
    reg  [31:0] ex_target;
    reg  [31:0] ex_pc;
    wire        if_pred_taken;
    wire [31:0] if_pred_target;
    wire        ex_mispredict;
    wire [31:0] ex_correct_pc;

    branch_predictor #(.INDEX_BITS(3), .HIST_BITS(0)) dut (
        .clk(clk), .rst_n(rst_n), .enable(enable), .if_pc(if_pc), .stall(stall), .flush(flush),
        .ex_valid(ex_valid), .ex_branch(ex_branch), .ex_jump(ex_jump), .ex_taken(ex_taken),
        .ex_target(ex_target), .ex_pc(ex_pc), .if_pred_taken(if_pred_taken),
        .if_pred_target(if_pred_target), .ex_mispredict(ex_mispredict), .ex_correct_pc(ex_correct_pc)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "check.vh"

    integer i;
    integer seed;
    reg [31:0] rnd;

    reg predicted;
    reg mispredicted;

    task run_branch;
        input [31:0] pc;
        input        is_jump;
        input        taken;
        input [31:0] target;
        begin
            @(negedge clk);
            if_pc = pc;
            #1;
            predicted = if_pred_taken;
            @(negedge clk);
            if_pc = 32'h0000_0F00;
            @(negedge clk);
            ex_valid = 1'b1;
            ex_branch = !is_jump;
            ex_jump = is_jump;
            ex_taken = taken;
            ex_target = target;
            ex_pc = pc;
            #1;
            mispredicted = ex_mispredict;
            check_eq("correct pc", ex_correct_pc, taken ? target : pc + 32'd4);
            @(negedge clk);
            ex_valid = 1'b0;
            ex_branch = 1'b0;
            ex_jump = 1'b0;
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        seed = 7;
        enable = 1'b1;
        stall = 1'b0;
        flush = 1'b0;
        ex_valid = 1'b0;
        ex_branch = 1'b0;
        ex_jump = 1'b0;
        ex_taken = 1'b0;
        ex_target = 32'd0;
        ex_pc = 32'd0;
        if_pc = 32'd0;
        rst_n = 1'b0;
        repeat (2) @(negedge clk);
        rst_n = 1'b1;

        run_branch(32'h40, 1'b0, 1'b1, 32'h80);
        check(!predicted, "cold prediction is not taken");
        check(mispredicted, "cold taken branch mispredicts");

        run_branch(32'h40, 1'b0, 1'b1, 32'h80);
        check(predicted, "weakly taken after one taken");
        check(!mispredicted, "correct taken prediction");

        run_branch(32'h40, 1'b0, 1'b1, 32'h80);
        run_branch(32'h40, 1'b0, 1'b0, 32'h80);
        check(mispredicted, "single not taken mispredicts");
        run_branch(32'h40, 1'b0, 1'b1, 32'h80);
        check(predicted, "2-bit hysteresis keeps taken");

        run_branch(32'h40, 1'b0, 1'b0, 32'h80);
        run_branch(32'h40, 1'b0, 1'b0, 32'h80);
        run_branch(32'h40, 1'b0, 1'b0, 32'h80);
        check(!predicted, "flips to not taken");
        check(!mispredicted, "correct not taken prediction");

        run_branch(32'h40, 1'b0, 1'b1, 32'h80);
        run_branch(32'h40, 1'b0, 1'b1, 32'h80);
        @(negedge clk);
        if_pc = 32'h40;
        #1;
        check(if_pred_taken, "trained entry hits");
        check_eq("stored target", if_pred_target, 32'h80);
        if_pc = 32'h60;
        #1;
        check(!if_pred_taken, "aliasing pc with other tag misses");

        run_branch(32'h44, 1'b1, 1'b1, 32'h100);
        run_branch(32'h44, 1'b1, 1'b1, 32'h100);
        check(predicted && !mispredicted, "jump predicted");
        run_branch(32'h44, 1'b1, 1'b1, 32'h200);
        check(predicted && mispredicted, "wrong target is a mispredict");

        @(negedge clk);
        if_pc = 32'h44;
        @(negedge clk);
        @(negedge clk);
        ex_valid = 1'b1;
        ex_taken = 1'b0;
        ex_pc = 32'h44;
        #1;
        check(ex_mispredict, "false taken prediction caught");
        check_eq("recovery pc", ex_correct_pc, 32'h48);
        @(negedge clk);
        ex_valid = 1'b0;

        @(negedge clk);
        if_pc = 32'h44;
        flush = 1'b1;
        @(negedge clk);
        flush = 1'b0;
        if_pc = 32'h0000_0F00;
        @(negedge clk);
        ex_valid = 1'b1;
        ex_taken = 1'b0;
        #1;
        check(!ex_mispredict, "flushed prediction is discarded");
        @(negedge clk);
        ex_valid = 1'b0;

        enable = 1'b0;
        if_pc = 32'h44;
        #1;
        check(!if_pred_taken, "disabled predicts not taken");
        enable = 1'b1;

        for (i = 0; i < 500; i = i + 1) begin
            rnd = $random(seed);
            run_branch({26'd0, rnd[3:0], 2'b00}, rnd[4], rnd[4] | rnd[5], {24'd0, rnd[11:6], 2'b00});
            if (!predicted)
                check(mispredicted == (rnd[4] | rnd[5]), "not-taken prediction outcome");
        end

        rst_n = 1'b0;
        @(negedge clk);
        rst_n = 1'b1;
        for (i = 0; i < 16; i = i + 1) begin
            if_pc = i * 4;
            #1;
            check(!if_pred_taken, "table empty after reset");
        end

        $display("[tb_branch_predictor] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
