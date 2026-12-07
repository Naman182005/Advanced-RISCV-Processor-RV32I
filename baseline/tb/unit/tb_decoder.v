`timescale 1ns/1ps

module tb_decoder;

    reg  [31:0] instr;
    reg         instr_valid;
    wire [3:0]  alu_op;
    wire [1:0]  op_a_sel;
    wire        op_b_sel;
    wire [2:0]  imm_sel;
    wire [1:0]  res_sel;
    wire        custom_sel;
    wire        reg_write;
    wire        mem_read;
    wire        mem_write;
    wire        mem_to_reg;
    wire        branch;
    wire        jump;
    wire        jalr;
    wire        uses_rs1;
    wire        uses_rs2;
    wire        valid;
    wire        illegal;

    integer checks;
    integer failures;
    integer directed_checks;
    integer sweep_checks;
    integer random_checks;
    integer seed;
    integer v;
    integer o;
    integer f;
    integer g;
    integer n;

    reg [8*16-1:0] tname;
    reg [31:0]     word;
    reg [31:0]     r0;
    reg [31:0]     r1;
    reg [31:0]     r2;
    reg [31:0]     r3;
    reg [6:0]      rnd_opc;
    reg [6:0]      rnd_f7;
    reg [4:0]      rnd_rd;
    reg [4:0]      rnd_rs2;
    reg            rnd_vin;

    localparam [6:0] P_LUI   = 7'b0110111;
    localparam [6:0] P_AUIPC = 7'b0010111;
    localparam [6:0] P_JAL   = 7'b1101111;
    localparam [6:0] P_JALR  = 7'b1100111;
    localparam [6:0] P_BR    = 7'b1100011;
    localparam [6:0] P_LOAD  = 7'b0000011;
    localparam [6:0] P_STORE = 7'b0100011;
    localparam [6:0] P_OPI   = 7'b0010011;
    localparam [6:0] P_OP    = 7'b0110011;
    localparam [6:0] P_C0    = 7'b0001011;
    localparam [6:0] P_MISC  = 7'b0001111;
    localparam [6:0] P_SYS   = 7'b1110011;

    localparam [8:0] F_NOP     = 9'b000000000;
    localparam [8:0] F_WR      = 9'b100000000;
    localparam [8:0] F_JAL     = 9'b100001000;
    localparam [8:0] F_JAL_X0  = 9'b000001000;
    localparam [8:0] F_JALR    = 9'b100001110;
    localparam [8:0] F_JALR_X0 = 9'b000001110;
    localparam [8:0] F_BR      = 9'b000010011;
    localparam [8:0] F_LW      = 9'b110100010;
    localparam [8:0] F_LW_X0   = 9'b010100010;
    localparam [8:0] F_SW      = 9'b001000011;
    localparam [8:0] F_OPI     = 9'b100000010;
    localparam [8:0] F_OPI_X0  = 9'b000000010;
    localparam [8:0] F_OPR     = 9'b100000011;
    localparam [8:0] F_OPR_X0  = 9'b000000011;

    localparam [23:0] ILLV = {1'b1, 1'b1, 22'd0};
    localparam [23:0] BUBV = 24'd0;

    wire [23:0] got_vec = {valid, illegal, reg_write, mem_read, mem_write, mem_to_reg,
                           branch, jump, jalr, uses_rs1, uses_rs2,
                           alu_op, op_a_sel, op_b_sel, imm_sel, res_sel, custom_sel};

    decoder dut (
        .instr(instr),
        .instr_valid(instr_valid),
        .alu_op(alu_op),
        .op_a_sel(op_a_sel),
        .op_b_sel(op_b_sel),
        .imm_sel(imm_sel),
        .res_sel(res_sel),
        .custom_sel(custom_sel),
        .reg_write(reg_write),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .mem_to_reg(mem_to_reg),
        .branch(branch),
        .jump(jump),
        .jalr(jalr),
        .uses_rs1(uses_rs1),
        .uses_rs2(uses_rs2),
        .valid(valid),
        .illegal(illegal)
    );

    function [31:0] rt;
        input [6:0] f7;
        input [2:0] f3;
        input [6:0] opc;
        begin
            rt = {f7, 5'd2, 5'd1, f3, 5'd3, opc};
        end
    endfunction

    function [31:0] it;
        input [11:0] imm12;
        input [2:0]  f3;
        input [6:0]  opc;
        begin
            it = {imm12, 5'd1, f3, 5'd3, opc};
        end
    endfunction

    function [31:0] st;
        input [2:0] f3;
        begin
            st = {7'd0, 5'd2, 5'd1, f3, 5'd0, 7'b0100011};
        end
    endfunction

    function [31:0] bt;
        input [2:0] f3;
        begin
            bt = {7'd0, 5'd2, 5'd1, f3, 5'd8, 7'b1100011};
        end
    endfunction

    function [31:0] ut;
        input [19:0] imm20;
        input [4:0]  rd;
        input [6:0]  opc;
        begin
            ut = {imm20, rd, opc};
        end
    endfunction

    function [31:0] jt;
        input [4:0] rd;
        begin
            jt = {1'b0, 10'd4, 1'b0, 8'd0, rd, 7'b1101111};
        end
    endfunction

    function [23:0] L;
        input [3:0] aop;
        input [1:0] asel;
        input       bsel;
        input [2:0] isel;
        input [1:0] rsel;
        input       csel;
        input [8:0] fl;
        begin
            L = {1'b1, 1'b0, fl, aop, asel, bsel, isel, rsel, csel};
        end
    endfunction

    function [23:0] ref_vec;
        input [31:0] w;
        input        vin;
        reg [6:0] opc;
        reg [2:0] f3;
        reg [6:0] f7;
        reg [4:0] rd;
        reg [4:0] rs2;
        reg [9:0] key;
        reg       ok;
        reg [3:0] aop;
        reg [1:0] asel;
        reg       bsel;
        reg [2:0] isel;
        reg [1:0] rsel;
        reg       csel;
        reg [8:0] fl;
        begin
            opc  = w[6:0];
            f3   = w[14:12];
            f7   = w[31:25];
            rd   = w[11:7];
            rs2  = w[24:20];
            key  = {f7, f3};
            ok   = 1'b0;
            aop  = 4'd0;
            asel = 2'd0;
            bsel = 1'b0;
            isel = 3'd0;
            rsel = 2'd0;
            csel = 1'b0;
            fl   = F_NOP;
            case (opc)
                7'b0110111: begin ok = 1'b1; asel = 2'd2; bsel = 1'b1; isel = 3'd3; fl = F_WR; end
                7'b0010111: begin ok = 1'b1; asel = 2'd1; bsel = 1'b1; isel = 3'd3; fl = F_WR; end
                7'b1101111: begin ok = 1'b1; isel = 3'd4; rsel = 2'd2; fl = F_JAL; end
                7'b1100111: if (f3 == 3'b000) begin ok = 1'b1; rsel = 2'd2; fl = F_JALR; end
                7'b1100011: if (f3 != 3'b010 && f3 != 3'b011) begin ok = 1'b1; isel = 3'd2; fl = F_BR; end
                7'b0000011: if (f3 == 3'b010) begin ok = 1'b1; bsel = 1'b1; fl = F_LW; end
                7'b0100011: if (f3 == 3'b010) begin ok = 1'b1; bsel = 1'b1; isel = 3'd1; fl = F_SW; end
                7'b0010011: begin
                    bsel = 1'b1;
                    fl   = F_OPI;
                    casez (key)
                        10'b???????000: begin ok = 1'b1; aop = 4'd0; end
                        10'b???????010: begin ok = 1'b1; aop = 4'd3; end
                        10'b???????011: begin ok = 1'b1; aop = 4'd4; end
                        10'b???????100: begin ok = 1'b1; aop = 4'd5; end
                        10'b???????110: begin ok = 1'b1; aop = 4'd8; end
                        10'b???????111: begin ok = 1'b1; aop = 4'd9; end
                        10'b0000000001: begin ok = 1'b1; aop = 4'd2; end
                        10'b0000000101: begin ok = 1'b1; aop = 4'd6; end
                        10'b0100000101: begin ok = 1'b1; aop = 4'd7; end
                        default: ok = 1'b0;
                    endcase
                end
                7'b0110011: begin
                    fl = F_OPR;
                    case (key)
                        10'b0000000000: begin ok = 1'b1; aop = 4'd0; end
                        10'b0100000000: begin ok = 1'b1; aop = 4'd1; end
                        10'b0000000001: begin ok = 1'b1; aop = 4'd2; end
                        10'b0000000010: begin ok = 1'b1; aop = 4'd3; end
                        10'b0000000011: begin ok = 1'b1; aop = 4'd4; end
                        10'b0000000100: begin ok = 1'b1; aop = 4'd5; end
                        10'b0000000101: begin ok = 1'b1; aop = 4'd6; end
                        10'b0100000101: begin ok = 1'b1; aop = 4'd7; end
                        10'b0000000110: begin ok = 1'b1; aop = 4'd8; end
                        10'b0000000111: begin ok = 1'b1; aop = 4'd9; end
                        default: ok = 1'b0;
                    endcase
                end
                7'b0001011: begin
                    rsel = 2'd1;
                    if (key == 10'b0000000000) begin
                        ok = 1'b1; csel = 1'b0; fl = F_OPR;
                    end else if (key == 10'b0000000001 && rs2 == 5'd0) begin
                        ok = 1'b1; csel = 1'b1; fl = F_OPI;
                    end
                end
                7'b0001111: if (f3 == 3'b000) ok = 1'b1;
                7'b1110011: if (w == 32'h00000073 || w == 32'h00100073) ok = 1'b1;
                default: ok = 1'b0;
            endcase
            if (ok && rd == 5'd0)
                fl[8] = 1'b0;
            if (!vin)
                ref_vec = BUBV;
            else if (!ok)
                ref_vec = ILLV;
            else
                ref_vec = {1'b1, 1'b0, fl, aop, asel, bsel, isel, rsel, csel};
        end
    endfunction

    task fld;
        input [8*12-1:0] fname;
        input [31:0]     got;
        input [31:0]     want;
        begin
            checks = checks + 1;
            if (got !== want) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s instr=%h instr_valid=%b field=%0s expected=%0h got=%0h",
                             tname, instr, instr_valid, fname, want, got);
            end
        end
    endtask

    task run_case;
        input [8*16-1:0] name;
        input [31:0]     ins;
        input            vin;
        input [23:0]     want;
        begin
            tname       = name;
            instr       = ins;
            instr_valid = vin;
            #1;
            fld("valid",      valid,      want[23]);
            fld("illegal",    illegal,    want[22]);
            fld("reg_write",  reg_write,  want[21]);
            fld("mem_read",   mem_read,   want[20]);
            fld("mem_write",  mem_write,  want[19]);
            fld("mem_to_reg", mem_to_reg, want[18]);
            fld("branch",     branch,     want[17]);
            fld("jump",       jump,       want[16]);
            fld("jalr",       jalr,       want[15]);
            fld("uses_rs1",   uses_rs1,   want[14]);
            fld("uses_rs2",   uses_rs2,   want[13]);
            fld("alu_op",     alu_op,     want[12:9]);
            fld("op_a_sel",   op_a_sel,   want[8:7]);
            fld("op_b_sel",   op_b_sel,   want[6]);
            fld("imm_sel",    imm_sel,    want[5:3]);
            fld("res_sel",    res_sel,    want[2:1]);
            fld("custom_sel", custom_sel, want[0]);
        end
    endtask

    task check_word;
        input [31:0] ins;
        input        vin;
        reg   [23:0] want;
        begin
            instr       = ins;
            instr_valid = vin;
            #1;
            want   = ref_vec(ins, vin);
            checks = checks + 1;
            if (got_vec !== want) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL sweep/random instr=%h instr_valid=%b expected=%h got=%h",
                             ins, vin, want, got_vec);
            end
        end
    endtask

    initial begin
        $dumpfile("sim/tb_decoder.vcd");
        $dumpvars(0, tb_decoder);
    end

    initial begin
        #100000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks      = 0;
        failures    = 0;
        seed        = 32'hDEC0DE;
        instr       = 32'd0;
        instr_valid = 1'b0;
        tname       = "init";
        #5;

        run_case("LUI",      ut(20'h12345, 5'd3, P_LUI),   1'b1, L(4'd0, 2'd2, 1'b1, 3'd3, 2'd0, 1'b0, F_WR));
        run_case("AUIPC",    ut(20'h12345, 5'd3, P_AUIPC), 1'b1, L(4'd0, 2'd1, 1'b1, 3'd3, 2'd0, 1'b0, F_WR));
        run_case("JAL",      jt(5'd1),                     1'b1, L(4'd0, 2'd0, 1'b0, 3'd4, 2'd2, 1'b0, F_JAL));
        run_case("JALR",     it(12'd4, 3'b000, P_JALR),    1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd2, 1'b0, F_JALR));

        run_case("BEQ",      bt(3'b000), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));
        run_case("BNE",      bt(3'b001), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));
        run_case("BLT",      bt(3'b100), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));
        run_case("BGE",      bt(3'b101), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));
        run_case("BLTU",     bt(3'b110), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));
        run_case("BGEU",     bt(3'b111), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));

        run_case("LW",       it(12'd0, 3'b010, P_LOAD), 1'b1, L(4'd0, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_LW));
        run_case("SW",       st(3'b010),                1'b1, L(4'd0, 2'd0, 1'b1, 3'd1, 2'd0, 1'b0, F_SW));

        run_case("ADDI",     it(12'd5,           3'b000, P_OPI), 1'b1, L(4'd0, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("SLTI",     it(12'd5,           3'b010, P_OPI), 1'b1, L(4'd3, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("SLTIU",    it(12'd5,           3'b011, P_OPI), 1'b1, L(4'd4, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("XORI",     it(12'd5,           3'b100, P_OPI), 1'b1, L(4'd5, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("ORI",      it(12'd5,           3'b110, P_OPI), 1'b1, L(4'd8, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("ANDI",     it(12'd5,           3'b111, P_OPI), 1'b1, L(4'd9, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("SLLI",     it({7'h00, 5'd3},   3'b001, P_OPI), 1'b1, L(4'd2, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("SRLI",     it({7'h00, 5'd3},   3'b101, P_OPI), 1'b1, L(4'd6, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("SRAI",     it({7'h20, 5'd3},   3'b101, P_OPI), 1'b1, L(4'd7, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));

        run_case("ADD",      rt(7'h00, 3'b000, P_OP), 1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("SUB",      rt(7'h20, 3'b000, P_OP), 1'b1, L(4'd1, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("SLL",      rt(7'h00, 3'b001, P_OP), 1'b1, L(4'd2, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("SLT",      rt(7'h00, 3'b010, P_OP), 1'b1, L(4'd3, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("SLTU",     rt(7'h00, 3'b011, P_OP), 1'b1, L(4'd4, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("XOR",      rt(7'h00, 3'b100, P_OP), 1'b1, L(4'd5, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("SRL",      rt(7'h00, 3'b101, P_OP), 1'b1, L(4'd6, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("SRA",      rt(7'h20, 3'b101, P_OP), 1'b1, L(4'd7, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("OR",       rt(7'h00, 3'b110, P_OP), 1'b1, L(4'd8, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("AND",      rt(7'h00, 3'b111, P_OP), 1'b1, L(4'd9, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));

        run_case("SADD",     rt(7'h00, 3'b000, P_C0),                    1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd1, 1'b0, F_OPR));
        run_case("CPOP",     {7'h00, 5'd0, 5'd1, 3'b001, 5'd3, P_C0},    1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd1, 1'b1, F_OPI));

        run_case("FENCE",    32'h0FF0000F,                               1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_NOP));
        run_case("FENCE_REGS", it(12'h0FF, 3'b000, P_MISC),              1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_NOP));
        run_case("ECALL",    32'h00000073,                               1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_NOP));
        run_case("EBREAK",   32'h00100073,                               1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_NOP));

        run_case("P2_ADDI",  32'h00500093, 1'b1, L(4'd0, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI));
        run_case("P2_ADD",   32'h002081B3, 1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR));
        run_case("P2_LW",    32'h0000A103, 1'b1, L(4'd0, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_LW));
        run_case("P2_SW",    32'h0020A023, 1'b1, L(4'd0, 2'd0, 1'b1, 3'd1, 2'd0, 1'b0, F_SW));
        run_case("P2_BEQ",   32'h00208463, 1'b1, L(4'd0, 2'd0, 1'b0, 3'd2, 2'd0, 1'b0, F_BR));
        run_case("P2_JAL",   32'h008000EF, 1'b1, L(4'd0, 2'd0, 1'b0, 3'd4, 2'd2, 1'b0, F_JAL));
        run_case("P2_SADD",  32'h0020818B, 1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd1, 1'b0, F_OPR));
        run_case("P2_CPOP",  32'h0002128B, 1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd1, 1'b1, F_OPI));

        run_case("LUI_X0",   ut(20'h12345, 5'd0, P_LUI),                1'b1, L(4'd0, 2'd2, 1'b1, 3'd3, 2'd0, 1'b0, F_NOP));
        run_case("ADDI_X0",  {12'd5, 5'd1, 3'b000, 5'd0, P_OPI},        1'b1, L(4'd0, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_OPI_X0));
        run_case("ADD_X0",   {7'h00, 5'd2, 5'd1, 3'b000, 5'd0, P_OP},   1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd0, 1'b0, F_OPR_X0));
        run_case("LW_X0",    {12'd0, 5'd1, 3'b010, 5'd0, P_LOAD},       1'b1, L(4'd0, 2'd0, 1'b1, 3'd0, 2'd0, 1'b0, F_LW_X0));
        run_case("JAL_X0",   jt(5'd0),                                  1'b1, L(4'd0, 2'd0, 1'b0, 3'd4, 2'd2, 1'b0, F_JAL_X0));
        run_case("JALR_X0",  {12'd0, 5'd1, 3'b000, 5'd0, P_JALR},       1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd2, 1'b0, F_JALR_X0));
        run_case("SADD_X0",  {7'h00, 5'd2, 5'd1, 3'b000, 5'd0, P_C0},   1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd1, 1'b0, F_OPR_X0));
        run_case("CPOP_X0",  {7'h00, 5'd0, 5'd1, 3'b001, 5'd0, P_C0},   1'b1, L(4'd0, 2'd0, 1'b0, 3'd0, 2'd1, 1'b1, F_OPI_X0));

        run_case("ILL_ZERO",    32'h00000000, 1'b1, ILLV);
        run_case("ILL_ONES",    32'hFFFFFFFF, 1'b1, ILLV);
        run_case("ILL_LOADFP",  rt(7'h00, 3'b000, 7'b0000111), 1'b1, ILLV);
        run_case("ILL_STOREFP", rt(7'h00, 3'b000, 7'b0100111), 1'b1, ILLV);
        run_case("ILL_MADD",    rt(7'h00, 3'b000, 7'b1000011), 1'b1, ILLV);
        run_case("ILL_OPFP",    rt(7'h00, 3'b000, 7'b1010011), 1'b1, ILLV);
        run_case("ILL_AMO",     rt(7'h00, 3'b010, 7'b0101111), 1'b1, ILLV);
        run_case("ILL_CUSTOM1", rt(7'h00, 3'b000, 7'b0101011), 1'b1, ILLV);
        run_case("ILL_CUSTOM2", rt(7'h00, 3'b000, 7'b1011011), 1'b1, ILLV);
        run_case("ILL_CUSTOM3", rt(7'h00, 3'b000, 7'b1111011), 1'b1, ILLV);
        run_case("ILL_OP32",    rt(7'h00, 3'b000, 7'b0111011), 1'b1, ILLV);
        run_case("ILL_OPIMM32", rt(7'h00, 3'b000, 7'b0011011), 1'b1, ILLV);

        run_case("ILL_BR_010",  bt(3'b010), 1'b1, ILLV);
        run_case("ILL_BR_011",  bt(3'b011), 1'b1, ILLV);

        run_case("ILL_LB",      it(12'd0, 3'b000, P_LOAD), 1'b1, ILLV);
        run_case("ILL_LH",      it(12'd0, 3'b001, P_LOAD), 1'b1, ILLV);
        run_case("ILL_LD_011",  it(12'd0, 3'b011, P_LOAD), 1'b1, ILLV);
        run_case("ILL_LBU",     it(12'd0, 3'b100, P_LOAD), 1'b1, ILLV);
        run_case("ILL_LHU",     it(12'd0, 3'b101, P_LOAD), 1'b1, ILLV);
        run_case("ILL_LD_110",  it(12'd0, 3'b110, P_LOAD), 1'b1, ILLV);
        run_case("ILL_LD_111",  it(12'd0, 3'b111, P_LOAD), 1'b1, ILLV);

        run_case("ILL_SB",      st(3'b000), 1'b1, ILLV);
        run_case("ILL_SH",      st(3'b001), 1'b1, ILLV);
        run_case("ILL_ST_011",  st(3'b011), 1'b1, ILLV);
        run_case("ILL_ST_100",  st(3'b100), 1'b1, ILLV);
        run_case("ILL_ST_101",  st(3'b101), 1'b1, ILLV);
        run_case("ILL_ST_110",  st(3'b110), 1'b1, ILLV);
        run_case("ILL_ST_111",  st(3'b111), 1'b1, ILLV);

        run_case("ILL_JALR_001", it(12'd0, 3'b001, P_JALR), 1'b1, ILLV);
        run_case("ILL_JALR_010", it(12'd0, 3'b010, P_JALR), 1'b1, ILLV);
        run_case("ILL_JALR_100", it(12'd0, 3'b100, P_JALR), 1'b1, ILLV);
        run_case("ILL_JALR_111", it(12'd0, 3'b111, P_JALR), 1'b1, ILLV);

        run_case("ILL_SLLI_20",  it({7'h20, 5'd3}, 3'b001, P_OPI), 1'b1, ILLV);
        run_case("ILL_SLLI_01",  it({7'h01, 5'd3}, 3'b001, P_OPI), 1'b1, ILLV);
        run_case("ILL_SLLI_7F",  it({7'h7F, 5'd3}, 3'b001, P_OPI), 1'b1, ILLV);
        run_case("ILL_SRLI_01",  it({7'h01, 5'd3}, 3'b101, P_OPI), 1'b1, ILLV);
        run_case("ILL_SRAI_21",  it({7'h21, 5'd3}, 3'b101, P_OPI), 1'b1, ILLV);
        run_case("ILL_SRI_10",   it({7'h10, 5'd3}, 3'b101, P_OPI), 1'b1, ILLV);
        run_case("ILL_SRI_40",   it({7'h40, 5'd3}, 3'b101, P_OPI), 1'b1, ILLV);

        run_case("ILL_MUL",     rt(7'h01, 3'b000, P_OP), 1'b1, ILLV);
        run_case("ILL_ADD_7F",  rt(7'h7F, 3'b000, P_OP), 1'b1, ILLV);
        run_case("ILL_SUB_60",  rt(7'h60, 3'b000, P_OP), 1'b1, ILLV);
        run_case("ILL_SLL_20",  rt(7'h20, 3'b001, P_OP), 1'b1, ILLV);
        run_case("ILL_SLT_20",  rt(7'h20, 3'b010, P_OP), 1'b1, ILLV);
        run_case("ILL_SLTU_20", rt(7'h20, 3'b011, P_OP), 1'b1, ILLV);
        run_case("ILL_XOR_20",  rt(7'h20, 3'b100, P_OP), 1'b1, ILLV);
        run_case("ILL_SRL_01",  rt(7'h01, 3'b101, P_OP), 1'b1, ILLV);
        run_case("ILL_SRA_21",  rt(7'h21, 3'b101, P_OP), 1'b1, ILLV);
        run_case("ILL_OR_20",   rt(7'h20, 3'b110, P_OP), 1'b1, ILLV);
        run_case("ILL_AND_20",  rt(7'h20, 3'b111, P_OP), 1'b1, ILLV);

        run_case("ILL_SADD_01", rt(7'h01, 3'b000, P_C0), 1'b1, ILLV);
        run_case("ILL_SADD_20", rt(7'h20, 3'b000, P_C0), 1'b1, ILLV);
        run_case("ILL_CPOP_R1", {7'h00, 5'd1,  5'd1, 3'b001, 5'd3, P_C0}, 1'b1, ILLV);
        run_case("ILL_CPOP_R31", {7'h00, 5'd31, 5'd1, 3'b001, 5'd3, P_C0}, 1'b1, ILLV);
        run_case("ILL_CPOP_F7", {7'h01, 5'd0,  5'd1, 3'b001, 5'd3, P_C0}, 1'b1, ILLV);
        run_case("ILL_C0_010",  rt(7'h00, 3'b010, P_C0), 1'b1, ILLV);
        run_case("ILL_C0_011",  rt(7'h00, 3'b011, P_C0), 1'b1, ILLV);
        run_case("ILL_C0_100",  rt(7'h00, 3'b100, P_C0), 1'b1, ILLV);
        run_case("ILL_C0_101",  rt(7'h00, 3'b101, P_C0), 1'b1, ILLV);
        run_case("ILL_C0_110",  rt(7'h00, 3'b110, P_C0), 1'b1, ILLV);
        run_case("ILL_C0_111",  rt(7'h00, 3'b111, P_C0), 1'b1, ILLV);

        run_case("ILL_FENCEI",  32'h0000100F,                1'b1, ILLV);
        run_case("ILL_FENCE_010", it(12'h0FF, 3'b010, P_MISC), 1'b1, ILLV);
        run_case("ILL_FENCE_111", it(12'h0FF, 3'b111, P_MISC), 1'b1, ILLV);

        run_case("ILL_ECALL_RD", 32'h000000F3,                1'b1, ILLV);
        run_case("ILL_ECALL_RS", 32'h00008073,                1'b1, ILLV);
        run_case("ILL_EBRK_RD",  it(12'h001, 3'b000, P_SYS),  1'b1, ILLV);
        run_case("ILL_SYS_002",  32'h00200073,                1'b1, ILLV);
        run_case("ILL_SRET",     32'h10200073,                1'b1, ILLV);
        run_case("ILL_MRET",     32'h30200073,                1'b1, ILLV);
        run_case("ILL_WFI",      32'h10500073,                1'b1, ILLV);
        run_case("ILL_CSRRW",    it(12'h300, 3'b001, P_SYS),  1'b1, ILLV);
        run_case("ILL_CSRRS",    it(12'h300, 3'b010, P_SYS),  1'b1, ILLV);
        run_case("ILL_CSRRC",    it(12'h300, 3'b011, P_SYS),  1'b1, ILLV);
        run_case("ILL_SYS_100",  it(12'h000, 3'b100, P_SYS),  1'b1, ILLV);
        run_case("ILL_CSRRWI",   it(12'h300, 3'b101, P_SYS),  1'b1, ILLV);
        run_case("ILL_CSRRSI",   it(12'h300, 3'b110, P_SYS),  1'b1, ILLV);
        run_case("ILL_CSRRCI",   it(12'h300, 3'b111, P_SYS),  1'b1, ILLV);
        run_case("ILL_X_INSTR",  32'hxxxxxxxx,                1'b1, ILLV);

        run_case("BUB_ADD",     rt(7'h00, 3'b000, P_OP),        1'b0, BUBV);
        run_case("BUB_ADDI",    it(12'd5, 3'b000, P_OPI),       1'b0, BUBV);
        run_case("BUB_LW",      it(12'd0, 3'b010, P_LOAD),      1'b0, BUBV);
        run_case("BUB_SW",      st(3'b010),                     1'b0, BUBV);
        run_case("BUB_BEQ",     bt(3'b000),                     1'b0, BUBV);
        run_case("BUB_JAL",     jt(5'd1),                       1'b0, BUBV);
        run_case("BUB_JALR",    it(12'd4, 3'b000, P_JALR),      1'b0, BUBV);
        run_case("BUB_LUI",     ut(20'h12345, 5'd3, P_LUI),     1'b0, BUBV);
        run_case("BUB_SADD",    rt(7'h00, 3'b000, P_C0),        1'b0, BUBV);
        run_case("BUB_CPOP",    {7'h00, 5'd0, 5'd1, 3'b001, 5'd3, P_C0}, 1'b0, BUBV);
        run_case("BUB_ECALL",   32'h00000073,                   1'b0, BUBV);
        run_case("BUB_ZERO",    32'h00000000,                   1'b0, BUBV);
        run_case("BUB_ONES",    32'hFFFFFFFF,                   1'b0, BUBV);
        run_case("BUB_CSRRW",   it(12'h300, 3'b001, P_SYS),     1'b0, BUBV);
        run_case("BUB_X_INSTR", 32'hxxxxxxxx,                   1'b0, BUBV);

        directed_checks = checks;
        $dumpoff;

        for (v = 0; v < 3; v = v + 1)
            for (o = 0; o < 128; o = o + 1)
                for (f = 0; f < 8; f = f + 1)
                    for (g = 0; g < 128; g = g + 1) begin
                        case (v)
                            0:       word = {g[6:0], 5'd0, 5'd3, f[2:0], 5'd5, o[6:0]};
                            1:       word = {g[6:0], 5'd1, 5'd3, f[2:0], 5'd0, o[6:0]};
                            default: word = {g[6:0], 5'd0, 5'd3, f[2:0], 5'd0, o[6:0]};
                        endcase
                        check_word(word, 1'b1);
                    end

        sweep_checks = checks - directed_checks;

        for (n = 0; n < 20000; n = n + 1) begin
            r0 = $random(seed);
            r1 = $random(seed);
            r2 = $random(seed);
            r3 = $random(seed);
            case (r0[3:0])
                4'd0:    rnd_opc = 7'b0110111;
                4'd1:    rnd_opc = 7'b0010111;
                4'd2:    rnd_opc = 7'b1101111;
                4'd3:    rnd_opc = 7'b1100111;
                4'd4:    rnd_opc = 7'b1100011;
                4'd5:    rnd_opc = 7'b0000011;
                4'd6:    rnd_opc = 7'b0100011;
                4'd7:    rnd_opc = 7'b0010011;
                4'd8:    rnd_opc = 7'b0110011;
                4'd9:    rnd_opc = 7'b0001011;
                4'd10:   rnd_opc = 7'b0001111;
                4'd11:   rnd_opc = 7'b1110011;
                default: rnd_opc = r1[6:0];
            endcase
            case (r0[5:4])
                2'd0:    rnd_f7 = 7'b0000000;
                2'd1:    rnd_f7 = 7'b0100000;
                default: rnd_f7 = r1[31:25];
            endcase
            rnd_rs2 = (r0[8:6]  == 3'd0) ? 5'd0 : r2[24:20];
            rnd_rd  = (r0[11:9] == 3'd0) ? 5'd0 : r2[11:7];
            word    = {rnd_f7, rnd_rs2, r2[19:15], r1[14:12], rnd_rd, rnd_opc};
            if (r0[15:12] == 4'd0)
                word = 32'h00000073;
            else if (r0[15:12] == 4'd1)
                word = 32'h00100073;
            else if (r0[15:12] == 4'd2)
                word = r3;
            rnd_vin = (r0[18:16] != 3'd0);
            check_word(word, rnd_vin);
        end

        random_checks = checks - directed_checks - sweep_checks;

        $display("[tb_decoder] directed_checks=%0d sweep_checks=%0d random_checks=%0d",
                 directed_checks, sweep_checks, random_checks);
        $display("[tb_decoder] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
