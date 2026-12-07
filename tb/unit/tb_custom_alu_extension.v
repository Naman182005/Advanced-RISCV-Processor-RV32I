`timescale 1ns/1ps
`include "defs.vh"

module tb_custom_alu_extension;

    reg  [31:0] a;
    reg  [31:0] b;
    reg         sel;
    wire [31:0] result;

    integer checks;
    integer failures;
    integer i;
    integer k;
    integer seed;
    reg [31:0] r;
    reg [31:0] r2;

    custom_alu_extension dut (.a(a), .b(b), .custom_sel(sel), .result(result));

    task check;
        input [8*20-1:0] name;
        input [31:0] want;
        begin
            #1;
            checks = checks + 1;
            if (result !== want) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s sel=%b a=%h b=%h expected=%h got=%h", name, sel, a, b, want, result);
            end
        end
    endtask

    function [31:0] model_sadd;
        input [31:0] x;
        input [31:0] y;
        reg signed [32:0] t;
        begin
            t = $signed({x[31], x}) + $signed({y[31], y});
            if (t > 33'sd2147483647)
                model_sadd = 32'h7FFFFFFF;
            else if (t < -33'sd2147483648)
                model_sadd = 32'h80000000;
            else
                model_sadd = t[31:0];
        end
    endfunction

    function [31:0] model_cpop;
        input [31:0] x;
        integer j;
        integer c;
        begin
            c = 0;
            for (j = 0; j < 32; j = j + 1)
                if (x[j]) c = c + 1;
            model_cpop = c;
        end
    endfunction

    task sadd_case;
        input [31:0] x;
        input [31:0] y;
        input [31:0] want;
        begin
            a = x; b = y; sel = `CUSTOM_SADD;
            check("sadd", want);
        end
    endtask

    task cpop_case;
        input [31:0] x;
        input [31:0] want;
        begin
            a = x; b = 32'd0; sel = `CUSTOM_CPOP;
            check("cpop", want);
        end
    endtask

    initial begin
        $dumpfile("sim/tb_custom_alu_extension.vcd");
        $dumpvars(0, tb_custom_alu_extension);
    end

    initial begin
        checks = 0;
        failures = 0;
        seed = 32'h5ADD;
        a = 0; b = 0; sel = 0;

        sadd_case(32'h7FFFFFFF, 32'h00000001, 32'h7FFFFFFF);
        sadd_case(32'h80000000, 32'hFFFFFFFF, 32'h80000000);
        sadd_case(32'hFFFFFFFB, 32'h00000003, 32'hFFFFFFFE);
        sadd_case(32'h00000000, 32'h00000000, 32'h00000000);
        sadd_case(32'h00000001, 32'h00000001, 32'h00000002);
        sadd_case(32'h7FFFFFFF, 32'h7FFFFFFF, 32'h7FFFFFFF);
        sadd_case(32'h80000000, 32'h80000000, 32'h80000000);
        sadd_case(32'h7FFFFFFF, 32'h80000000, 32'hFFFFFFFF);
        sadd_case(32'h7FFFFFFE, 32'h00000001, 32'h7FFFFFFF);
        sadd_case(32'h80000001, 32'hFFFFFFFF, 32'h80000000);
        sadd_case(32'h80000001, 32'hFFFFFFFE, 32'h80000000);
        sadd_case(32'hFFFFFFFF, 32'hFFFFFFFF, 32'hFFFFFFFE);
        sadd_case(32'h40000000, 32'h40000000, 32'h7FFFFFFF);
        sadd_case(32'hC0000000, 32'hBFFFFFFF, 32'h80000000);
        sadd_case(32'hC0000000, 32'hC0000000, 32'h80000000);

        cpop_case(32'h00000000, 32'd0);
        cpop_case(32'hFFFFFFFF, 32'd32);
        cpop_case(32'h80000001, 32'd2);
        cpop_case(32'h00000001, 32'd1);
        cpop_case(32'h80000000, 32'd1);
        cpop_case(32'hAAAAAAAA, 32'd16);
        cpop_case(32'h55555555, 32'd16);
        cpop_case(32'h0000FFFF, 32'd16);
        cpop_case(32'h7FFFFFFF, 32'd31);
        cpop_case(32'hFFFFFFFE, 32'd31);

        for (i = 0; i < 32; i = i + 1) begin
            cpop_case(32'd1 << i, 32'd1);
            cpop_case(~(32'd1 << i), 32'd31);
            cpop_case((32'hFFFFFFFF >> i), 32'd32 - i);
        end

        a = 32'h0000000F; b = 32'hFFFFFFFF; sel = `CUSTOM_CPOP;
        check("cpop ignores b", 32'd4);
        a = 32'h7FFFFFFF; b = 32'h00000001; sel = `CUSTOM_SADD;
        check("sel switch sadd", 32'h7FFFFFFF);
        sel = `CUSTOM_CPOP;
        check("sel switch cpop", 32'd31);

        for (i = 0; i < 20000; i = i + 1) begin
            r = $random(seed);
            r2 = $random(seed);
            k = i % 4;
            if (k == 1) begin r = {r[31], 31'h7FFFFFFF ^ (r[30:0] & 31'h000000FF)}; end
            if (k == 2) begin r = r & 32'h000000FF; r2 = r2 & 32'h000000FF; end
            if (k == 3) begin r = {~r[31], r[30:0]}; r2 = {~r2[31], r2[30:0]} | 32'h80000000; end
            a = r; b = r2;
            sel = `CUSTOM_SADD;
            check("rand sadd", model_sadd(r, r2));
            sel = `CUSTOM_CPOP;
            check("rand cpop", model_cpop(r));
        end

        $display("[tb_custom_alu_extension] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
