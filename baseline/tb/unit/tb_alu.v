`timescale 1ns/1ps

module tb_alu;

    reg  [31:0] a;
    reg  [31:0] b;
    reg  [3:0]  alu_op;
    wire [31:0] result;

    integer checks;
    integer failures;
    integer i;
    integer op_idx;
    integer seed;

    reg [31:0] rand_a;
    reg [31:0] rand_b;

    alu dut (
        .a(a),
        .b(b),
        .alu_op(alu_op),
        .result(result)
    );

    function [31:0] ref_alu;
        input [3:0]  op;
        input [31:0] x;
        input [31:0] y;
        reg signed [31:0] xs;
        reg signed [31:0] ys;
        begin
            xs = x;
            ys = y;
            case (op)
                4'b0000: ref_alu = x + y;
                4'b0001: ref_alu = x - y;
                4'b0010: ref_alu = x << y[4:0];
                4'b0011: ref_alu = (xs < ys) ? 32'd1 : 32'd0;
                4'b0100: ref_alu = (x < y) ? 32'd1 : 32'd0;
                4'b0101: ref_alu = x ^ y;
                4'b0110: ref_alu = x >> y[4:0];
                4'b0111: ref_alu = xs >>> y[4:0];
                4'b1000: ref_alu = x | y;
                4'b1001: ref_alu = x & y;
                default: ref_alu = 32'd0;
            endcase
        end
    endfunction

    task check;
        input [3:0]  op;
        input [31:0] in_a;
        input [31:0] in_b;
        input [31:0] want;
        begin
            alu_op = op;
            a      = in_a;
            b      = in_b;
            #1;
            checks = checks + 1;
            if (result !== want) begin
                failures = failures + 1;
                $display("FAIL alu_op=%b a=%h b=%h expected=%h got=%h", op, in_a, in_b, want, result);
            end
        end
    endtask

    initial begin
        $dumpfile("sim/tb_alu.vcd");
        $dumpvars(0, tb_alu);
    end

    initial begin
        checks   = 0;
        failures = 0;
        seed     = 32'h1234;
        a        = 32'd0;
        b        = 32'd0;
        alu_op   = 4'd0;
        #5;

        check(4'd0, 32'h00000005, 32'h00000003, 32'h00000008);
        check(4'd0, 32'hFFFFFFFF, 32'h00000001, 32'h00000000);
        check(4'd0, 32'h7FFFFFFF, 32'h00000001, 32'h80000000);
        check(4'd0, 32'h00000000, 32'h00000000, 32'h00000000);
        check(4'd0, 32'h80000000, 32'h80000000, 32'h00000000);
        check(4'd1, 32'h00000005, 32'h00000003, 32'h00000002);
        check(4'd1, 32'h00000003, 32'h00000005, 32'hFFFFFFFE);
        check(4'd1, 32'h00000000, 32'h00000001, 32'hFFFFFFFF);
        check(4'd1, 32'h80000000, 32'h00000001, 32'h7FFFFFFF);
        check(4'd1, 32'h00000000, 32'h00000000, 32'h00000000);
        check(4'd1, 32'h12345678, 32'h12345678, 32'h00000000);
        check(4'd2, 32'h00000001, 32'h00000000, 32'h00000001);
        check(4'd2, 32'h00000001, 32'h0000001F, 32'h80000000);
        check(4'd2, 32'hFFFFFFFF, 32'h00000004, 32'hFFFFFFF0);
        check(4'd2, 32'h00000001, 32'h00000020, 32'h00000001);
        check(4'd2, 32'h00000002, 32'hFFFFFFE1, 32'h00000004);
        check(4'd3, 32'hFFFFFFFF, 32'h00000001, 32'h00000001);
        check(4'd3, 32'h00000001, 32'hFFFFFFFF, 32'h00000000);
        check(4'd3, 32'h80000000, 32'h7FFFFFFF, 32'h00000001);
        check(4'd3, 32'h7FFFFFFF, 32'h80000000, 32'h00000000);
        check(4'd3, 32'h00000005, 32'h00000005, 32'h00000000);
        check(4'd3, 32'h00000000, 32'h00000000, 32'h00000000);
        check(4'd4, 32'hFFFFFFFF, 32'h00000001, 32'h00000000);
        check(4'd4, 32'h00000001, 32'hFFFFFFFF, 32'h00000001);
        check(4'd4, 32'h00000000, 32'h00000000, 32'h00000000);
        check(4'd4, 32'h80000000, 32'h7FFFFFFF, 32'h00000000);
        check(4'd4, 32'h7FFFFFFF, 32'h80000000, 32'h00000001);
        check(4'd5, 32'hAAAAAAAA, 32'h55555555, 32'hFFFFFFFF);
        check(4'd5, 32'h12345678, 32'h12345678, 32'h00000000);
        check(4'd5, 32'hFFFFFFFF, 32'h00000000, 32'hFFFFFFFF);
        check(4'd6, 32'h80000000, 32'h0000001F, 32'h00000001);
        check(4'd6, 32'hFFFFFFFF, 32'h00000004, 32'h0FFFFFFF);
        check(4'd6, 32'hDEADBEEF, 32'h00000000, 32'hDEADBEEF);
        check(4'd6, 32'hDEADBEEF, 32'h00000020, 32'hDEADBEEF);
        check(4'd6, 32'h80000000, 32'hFFFFFFFF, 32'h00000001);
        check(4'd7, 32'h80000000, 32'h0000001F, 32'hFFFFFFFF);
        check(4'd7, 32'h7FFFFFFF, 32'h00000004, 32'h07FFFFFF);
        check(4'd7, 32'hF0000000, 32'h00000004, 32'hFF000000);
        check(4'd7, 32'h80000000, 32'h00000000, 32'h80000000);
        check(4'd7, 32'h80000000, 32'h00000020, 32'h80000000);
        check(4'd7, 32'h80000000, 32'hFFFFFFFF, 32'hFFFFFFFF);
        check(4'd8, 32'hF0F0F0F0, 32'h0F0F0F0F, 32'hFFFFFFFF);
        check(4'd8, 32'h00000000, 32'h00000000, 32'h00000000);
        check(4'd8, 32'h80000000, 32'h00000001, 32'h80000001);
        check(4'd9, 32'hF0F0F0F0, 32'hFF00FF00, 32'hF000F000);
        check(4'd9, 32'hFFFFFFFF, 32'h00000000, 32'h00000000);
        check(4'd9, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'hFFFFFFFF);
        check(4'd10, 32'hDEADBEEF, 32'h0000001F, 32'h00000000);
        check(4'd11, 32'hDEADBEEF, 32'h0000001F, 32'h00000000);
        check(4'd12, 32'hDEADBEEF, 32'h0000001F, 32'h00000000);
        check(4'd13, 32'hDEADBEEF, 32'h0000001F, 32'h00000000);
        check(4'd14, 32'hDEADBEEF, 32'h0000001F, 32'h00000000);
        check(4'd15, 32'hDEADBEEF, 32'h0000001F, 32'h00000000);

        for (i = 0; i < 1000; i = i + 1) begin
            for (op_idx = 0; op_idx < 16; op_idx = op_idx + 1) begin
                rand_a = $random(seed);
                rand_b = $random(seed);
                if (i % 4 == 1) rand_b = {27'd0, rand_b[4:0]};
                if (i % 4 == 2) rand_a = {rand_a[31], 31'd0} | {31'd0, rand_a[0]};
                check(op_idx[3:0], rand_a, rand_b, ref_alu(op_idx[3:0], rand_a, rand_b));
            end
        end

        $display("[tb_alu] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
