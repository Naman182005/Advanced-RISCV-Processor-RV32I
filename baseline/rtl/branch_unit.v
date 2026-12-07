`timescale 1ns/1ps
`include "defs.vh"

module branch_unit (
    input  wire        valid,
    input  wire        branch,
    input  wire        jump,
    input  wire        jalr,
    input  wire [2:0]  funct3,
    input  wire [31:0] pc,
    input  wire [31:0] imm,
    input  wire [31:0] rs1,
    input  wire [31:0] rs2,
    output wire        redirect_taken,
    output wire [31:0] redirect_pc
);

    wire eq  = (rs1 == rs2);
    wire lt  = ($signed(rs1) < $signed(rs2));
    wire ltu = (rs1 < rs2);

    reg cond;

    always @(*) begin
        case (funct3)
            `BR_BEQ:  cond = eq;
            `BR_BNE:  cond = ~eq;
            `BR_BLT:  cond = lt;
            `BR_BGE:  cond = ~lt;
            `BR_BLTU: cond = ltu;
            `BR_BGEU: cond = ~ltu;
            default:  cond = 1'b0;
        endcase
    end

    wire [31:0] rel_target  = pc + imm;
    wire [31:0] jalr_sum    = rs1 + imm;
    wire [31:0] jalr_target = {jalr_sum[31:1], 1'b0};

    assign redirect_taken = valid & ((branch & cond) | jump | jalr);
    assign redirect_pc    = jalr ? jalr_target : rel_target;

endmodule
