`timescale 1ns/1ps
`include "defs.vh"

module alu (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [3:0]  alu_op,
    output reg  [31:0] result
);

    wire signed [31:0] a_signed = a;
    wire signed [31:0] b_signed = b;
    wire        [4:0]  shamt    = b[4:0];

    always @* begin
        case (alu_op)
            `ALU_ADD:  result = a + b;
            `ALU_SUB:  result = a - b;
            `ALU_SLL:  result = a << shamt;
            `ALU_SLT:  result = {31'd0, (a_signed < b_signed)};
            `ALU_SLTU: result = {31'd0, (a < b)};
            `ALU_XOR:  result = a ^ b;
            `ALU_SRL:  result = a >> shamt;
            `ALU_SRA:  result = a_signed >>> shamt;
            `ALU_OR:   result = a | b;
            `ALU_AND:  result = a & b;
            default:   result = 32'd0;
        endcase
    end

endmodule
