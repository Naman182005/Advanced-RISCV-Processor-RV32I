`timescale 1ns/1ps

module tb_immediate_generator;

    reg  [31:0] instr;
    reg  [2:0]  imm_sel;
    wire [31:0] imm;

    integer checks;
    integer failures;
    integer i;
    integer seed;

    reg [11:0] r12;
    reg [12:0] r13;
    reg [20:0] r21;
    reg [19:0] r20;
    reg [31:0] r32;

    immediate_generator dut (
        .instr(instr),
        .imm_sel(imm_sel),
        .imm(imm)
    );

    function [31:0] enc_i;
        input [11:0] v;
        begin
            enc_i = {v, 5'd1, 3'b000, 5'd2, 7'b0010011};
        end
    endfunction

    function [31:0] enc_s;
        input [11:0] v;
        begin
            enc_s = {v[11:5], 5'd2, 5'd1, 3'b010, v[4:0], 7'b0100011};
        end
    endfunction

    function [31:0] enc_b;
        input [12:0] v;
        begin
            enc_b = {v[12], v[10:5], 5'd2, 5'd1, 3'b000, v[4:1], v[11], 7'b1100011};
        end
    endfunction

    function [31:0] enc_u;
        input [19:0] v;
        begin
            enc_u = {v, 5'd1, 7'b0110111};
        end
    endfunction

    function [31:0] enc_j;
        input [20:0] v;
        begin
            enc_j = {v[20], v[10:1], v[11], v[19:12], 5'd1, 7'b1101111};
        end
    endfunction

    task check_imm;
        input [31:0] word;
        input [2:0]  sel;
        input [31:0] want;
        begin
            instr   = word;
            imm_sel = sel;
            #1;
            checks = checks + 1;
            if (imm !== want) begin
                failures = failures + 1;
                $display("FAIL instr=%h imm_sel=%0d expected=%h got=%h", word, sel, want, imm);
            end
        end
    endtask

    task roundtrip;
        input [11:0] v12;
        input [12:0] v13;
        input [20:0] v21;
        input [19:0] v20;
        begin
            check_imm(enc_i(v12), 3'd0, {{20{v12[11]}}, v12});
            check_imm(enc_s(v12), 3'd1, {{20{v12[11]}}, v12});
            check_imm(enc_b(v13), 3'd2, {{19{v13[12]}}, v13});
            check_imm(enc_u(v20), 3'd3, {v20, 12'd0});
            check_imm(enc_j(v21), 3'd4, {{11{v21[20]}}, v21});
        end
    endtask

    initial begin
        $dumpfile("sim/tb_immediate_generator.vcd");
        $dumpvars(0, tb_immediate_generator);
    end

    initial begin
        checks   = 0;
        failures = 0;
        seed     = 32'h5EED;
        instr    = 32'd0;
        imm_sel  = 3'd0;
        #5;

        check_imm(32'h00500093, 3'd0, 32'h00000005);
        check_imm(32'h0000A103, 3'd0, 32'h00000000);
        check_imm(32'h0020A023, 3'd1, 32'h00000000);
        check_imm(32'h00208463, 3'd2, 32'h00000008);
        check_imm(32'h008000EF, 3'd4, 32'h00000008);

        check_imm(32'h00008113, 3'd0, 32'h00000000);
        check_imm(32'h00108113, 3'd0, 32'h00000001);
        check_imm(32'h7FF08113, 3'd0, 32'h000007FF);
        check_imm(32'hFFF08113, 3'd0, 32'hFFFFFFFF);
        check_imm(32'h80008113, 3'd0, 32'hFFFFF800);
        check_imm(32'h0020A023, 3'd1, 32'h00000000);
        check_imm(32'h0020A0A3, 3'd1, 32'h00000001);
        check_imm(32'h7E20AFA3, 3'd1, 32'h000007FF);
        check_imm(32'hFE20AFA3, 3'd1, 32'hFFFFFFFF);
        check_imm(32'h8020A023, 3'd1, 32'hFFFFF800);
        check_imm(32'h00208063, 3'd2, 32'h00000000);
        check_imm(32'h00208163, 3'd2, 32'h00000002);
        check_imm(32'h00208463, 3'd2, 32'h00000008);
        check_imm(32'h7E208FE3, 3'd2, 32'h00000FFE);
        check_imm(32'hFE208FE3, 3'd2, 32'hFFFFFFFE);
        check_imm(32'h80208063, 3'd2, 32'hFFFFF000);
        check_imm(32'h000000B7, 3'd3, 32'h00000000);
        check_imm(32'h123450B7, 3'd3, 32'h12345000);
        check_imm(32'hFFFFF0B7, 3'd3, 32'hFFFFF000);
        check_imm(32'h800000B7, 3'd3, 32'h80000000);
        check_imm(32'h000000EF, 3'd4, 32'h00000000);
        check_imm(32'h002000EF, 3'd4, 32'h00000002);
        check_imm(32'h008000EF, 3'd4, 32'h00000008);
        check_imm(32'h7FFFF0EF, 3'd4, 32'h000FFFFE);
        check_imm(32'hFFFFF0EF, 3'd4, 32'hFFFFFFFE);
        check_imm(32'h800000EF, 3'd4, 32'hFFF00000);

        check_imm(32'hFFFFFFFF, 3'd5, 32'h00000000);
        check_imm(32'hFFFFFFFF, 3'd6, 32'h00000000);
        check_imm(32'hFFFFFFFF, 3'd7, 32'h00000000);

        roundtrip(12'h000, 13'h0000, 21'h000000, 20'h00000);
        roundtrip(12'h7FF, 13'h0FFE, 21'h0FFFFE, 20'h7FFFF);
        roundtrip(12'h800, 13'h1000, 21'h100000, 20'h80000);
        roundtrip(12'hFFF, 13'h1FFE, 21'h1FFFFE, 20'hFFFFF);
        roundtrip(12'h001, 13'h0002, 21'h000002, 20'h00001);
        roundtrip(12'hAAA, 13'h0AAA, 21'h0AAAAA, 20'hAAAAA);
        roundtrip(12'h555, 13'h1554, 21'h155554, 20'h55555);

        for (i = 0; i < 2000; i = i + 1) begin
            r12 = $random(seed);
            r13 = $random(seed);
            r13[0] = 1'b0;
            r21 = $random(seed);
            r21[0] = 1'b0;
            r20 = $random(seed);
            roundtrip(r12, r13, r21, r20);
        end

        for (i = 0; i < 500; i = i + 1) begin
            r32 = $random(seed);
            check_imm(r32, 3'd0, {{20{r32[31]}}, r32[31:20]});
            check_imm(r32, 3'd1, {{20{r32[31]}}, r32[31:25], r32[11:7]});
            check_imm(r32, 3'd2, {{19{r32[31]}}, r32[31], r32[7], r32[30:25], r32[11:8], 1'b0});
            check_imm(r32, 3'd3, {r32[31:12], 12'd0});
            check_imm(r32, 3'd4, {{11{r32[31]}}, r32[31], r32[19:12], r32[20], r32[30:21], 1'b0});
        end

        $display("[tb_immediate_generator] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
