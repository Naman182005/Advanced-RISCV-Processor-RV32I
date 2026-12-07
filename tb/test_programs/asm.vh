function [31:0] enc_r;
    input [6:0] f7;
    input [4:0] rs2;
    input [4:0] rs1;
    input [2:0] f3;
    input [4:0] rd;
    input [6:0] op;
    begin
        enc_r = {f7, rs2, rs1, f3, rd, op};
    end
endfunction

function [31:0] enc_i;
    input [31:0] imm;
    input [4:0]  rs1;
    input [2:0]  f3;
    input [4:0]  rd;
    input [6:0]  op;
    begin
        enc_i = {imm[11:0], rs1, f3, rd, op};
    end
endfunction

function [31:0] enc_s;
    input [31:0] imm;
    input [4:0]  rs2;
    input [4:0]  rs1;
    input [2:0]  f3;
    input [6:0]  op;
    begin
        enc_s = {imm[11:5], rs2, rs1, f3, imm[4:0], op};
    end
endfunction

function [31:0] enc_b;
    input [31:0] imm;
    input [4:0]  rs2;
    input [4:0]  rs1;
    input [2:0]  f3;
    input [6:0]  op;
    begin
        enc_b = {imm[12], imm[10:5], rs2, rs1, f3, imm[4:1], imm[11], op};
    end
endfunction

function [31:0] enc_u;
    input [31:0] imm20;
    input [4:0]  rd;
    input [6:0]  op;
    begin
        enc_u = {imm20[19:0], rd, op};
    end
endfunction

function [31:0] enc_j;
    input [31:0] imm;
    input [4:0]  rd;
    input [6:0]  op;
    begin
        enc_j = {imm[20], imm[10:1], imm[11], imm[19:12], rd, op};
    end
endfunction

function [31:0] a_addi;  input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_addi  = enc_i(imm, rs1, 3'b000, rd, 7'b0010011); endfunction
function [31:0] a_slti;  input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_slti  = enc_i(imm, rs1, 3'b010, rd, 7'b0010011); endfunction
function [31:0] a_sltiu; input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_sltiu = enc_i(imm, rs1, 3'b011, rd, 7'b0010011); endfunction
function [31:0] a_xori;  input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_xori  = enc_i(imm, rs1, 3'b100, rd, 7'b0010011); endfunction
function [31:0] a_ori;   input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_ori   = enc_i(imm, rs1, 3'b110, rd, 7'b0010011); endfunction
function [31:0] a_andi;  input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_andi  = enc_i(imm, rs1, 3'b111, rd, 7'b0010011); endfunction
function [31:0] a_slli;  input [4:0] rd; input [4:0] rs1; input [4:0] sh;   a_slli  = enc_i({7'b0000000, sh}, rs1, 3'b001, rd, 7'b0010011); endfunction
function [31:0] a_srli;  input [4:0] rd; input [4:0] rs1; input [4:0] sh;   a_srli  = enc_i({7'b0000000, sh}, rs1, 3'b101, rd, 7'b0010011); endfunction
function [31:0] a_srai;  input [4:0] rd; input [4:0] rs1; input [4:0] sh;   a_srai  = enc_i({7'b0100000, sh}, rs1, 3'b101, rd, 7'b0010011); endfunction

function [31:0] a_add;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_add  = enc_r(7'b0000000, rs2, rs1, 3'b000, rd, 7'b0110011); endfunction
function [31:0] a_sub;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_sub  = enc_r(7'b0100000, rs2, rs1, 3'b000, rd, 7'b0110011); endfunction
function [31:0] a_sll;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_sll  = enc_r(7'b0000000, rs2, rs1, 3'b001, rd, 7'b0110011); endfunction
function [31:0] a_slt;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_slt  = enc_r(7'b0000000, rs2, rs1, 3'b010, rd, 7'b0110011); endfunction
function [31:0] a_sltu; input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_sltu = enc_r(7'b0000000, rs2, rs1, 3'b011, rd, 7'b0110011); endfunction
function [31:0] a_xor;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_xor  = enc_r(7'b0000000, rs2, rs1, 3'b100, rd, 7'b0110011); endfunction
function [31:0] a_srl;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_srl  = enc_r(7'b0000000, rs2, rs1, 3'b101, rd, 7'b0110011); endfunction
function [31:0] a_sra;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_sra  = enc_r(7'b0100000, rs2, rs1, 3'b101, rd, 7'b0110011); endfunction
function [31:0] a_or;   input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_or   = enc_r(7'b0000000, rs2, rs1, 3'b110, rd, 7'b0110011); endfunction
function [31:0] a_and;  input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_and  = enc_r(7'b0000000, rs2, rs1, 3'b111, rd, 7'b0110011); endfunction

function [31:0] a_lui;   input [4:0] rd; input [31:0] imm20; a_lui   = enc_u(imm20, rd, 7'b0110111); endfunction
function [31:0] a_auipc; input [4:0] rd; input [31:0] imm20; a_auipc = enc_u(imm20, rd, 7'b0010111); endfunction

function [31:0] a_lw; input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_lw = enc_i(imm, rs1, 3'b010, rd, 7'b0000011); endfunction
function [31:0] a_sw; input [4:0] rs2; input [4:0] rs1; input [31:0] imm; a_sw = enc_s(imm, rs2, rs1, 3'b010, 7'b0100011); endfunction

function [31:0] a_beq;  input [4:0] rs1; input [4:0] rs2; input [31:0] imm; a_beq  = enc_b(imm, rs2, rs1, 3'b000, 7'b1100011); endfunction
function [31:0] a_bne;  input [4:0] rs1; input [4:0] rs2; input [31:0] imm; a_bne  = enc_b(imm, rs2, rs1, 3'b001, 7'b1100011); endfunction
function [31:0] a_blt;  input [4:0] rs1; input [4:0] rs2; input [31:0] imm; a_blt  = enc_b(imm, rs2, rs1, 3'b100, 7'b1100011); endfunction
function [31:0] a_bge;  input [4:0] rs1; input [4:0] rs2; input [31:0] imm; a_bge  = enc_b(imm, rs2, rs1, 3'b101, 7'b1100011); endfunction
function [31:0] a_bltu; input [4:0] rs1; input [4:0] rs2; input [31:0] imm; a_bltu = enc_b(imm, rs2, rs1, 3'b110, 7'b1100011); endfunction
function [31:0] a_bgeu; input [4:0] rs1; input [4:0] rs2; input [31:0] imm; a_bgeu = enc_b(imm, rs2, rs1, 3'b111, 7'b1100011); endfunction

function [31:0] a_jal;  input [4:0] rd; input [31:0] imm; a_jal = enc_j(imm, rd, 7'b1101111); endfunction
function [31:0] a_jalr; input [4:0] rd; input [4:0] rs1; input [31:0] imm; a_jalr = enc_i(imm, rs1, 3'b000, rd, 7'b1100111); endfunction

function [31:0] a_sadd; input [4:0] rd; input [4:0] rs1; input [4:0] rs2; a_sadd = enc_r(7'b0000000, rs2, rs1, 3'b000, rd, 7'b0001011); endfunction
function [31:0] a_cpop; input [4:0] rd; input [4:0] rs1; a_cpop = enc_r(7'b0000000, 5'd0, rs1, 3'b001, rd, 7'b0001011); endfunction

function [31:0] a_nop; input dummy; a_nop = 32'h00000013; endfunction
function [31:0] a_illegal; input dummy; a_illegal = 32'hFFFFFFFF; endfunction

function [31:0] a_csr;
    input [11:0] csr;
    input [4:0]  src;
    input [2:0]  f3;
    input [4:0]  rd;
    begin
        a_csr = {csr, src, f3, rd, 7'b1110011};
    end
endfunction
