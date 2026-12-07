`timescale 1ns/1ps

module id_ex_reg (
    input  wire        clk,
    input  wire        clk_data,
    input  wire        rst_n,
    input  wire        clear,
    input  wire [31:0] id_pc,
    input  wire [31:0] id_rs1_data,
    input  wire [31:0] id_rs2_data,
    input  wire [31:0] id_imm,
    input  wire [4:0]  id_rs1,
    input  wire [4:0]  id_rs2,
    input  wire [4:0]  id_rd,
    input  wire [2:0]  id_funct3,
    input  wire [3:0]  id_alu_op,
    input  wire [1:0]  id_op_a_sel,
    input  wire        id_op_b_sel,
    input  wire [1:0]  id_res_sel,
    input  wire        id_custom_sel,
    input  wire        id_mem_read,
    input  wire        id_mem_write,
    input  wire        id_reg_write,
    input  wire        id_mem_to_reg,
    input  wire        id_branch,
    input  wire        id_jump,
    input  wire        id_jalr,
    input  wire        id_uses_rs1,
    input  wire        id_uses_rs2,
    input  wire        id_valid,
    input  wire        id_illegal,
    output reg  [31:0] id_ex_pc,
    output reg  [31:0] id_ex_rs1_data,
    output reg  [31:0] id_ex_rs2_data,
    output reg  [31:0] id_ex_imm,
    output reg  [4:0]  id_ex_rs1,
    output reg  [4:0]  id_ex_rs2,
    output reg  [4:0]  id_ex_rd,
    output reg  [2:0]  id_ex_funct3,
    output reg  [3:0]  id_ex_alu_op,
    output reg  [1:0]  id_ex_op_a_sel,
    output reg         id_ex_op_b_sel,
    output reg  [1:0]  id_ex_res_sel,
    output reg         id_ex_custom_sel,
    output reg         id_ex_mem_read,
    output reg         id_ex_mem_write,
    output reg         id_ex_reg_write,
    output reg         id_ex_mem_to_reg,
    output reg         id_ex_branch,
    output reg         id_ex_jump,
    output reg         id_ex_jalr,
    output reg         id_ex_uses_rs1,
    output reg         id_ex_uses_rs2,
    output reg         id_ex_valid,
    output reg         id_ex_illegal
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_ex_alu_op     <= 4'd0;
            id_ex_op_a_sel   <= 2'd0;
            id_ex_op_b_sel   <= 1'b0;
            id_ex_res_sel    <= 2'd0;
            id_ex_custom_sel <= 1'b0;
            id_ex_mem_read   <= 1'b0;
            id_ex_mem_write  <= 1'b0;
            id_ex_reg_write  <= 1'b0;
            id_ex_mem_to_reg <= 1'b0;
            id_ex_branch     <= 1'b0;
            id_ex_jump       <= 1'b0;
            id_ex_jalr       <= 1'b0;
            id_ex_uses_rs1   <= 1'b0;
            id_ex_uses_rs2   <= 1'b0;
            id_ex_valid      <= 1'b0;
            id_ex_illegal    <= 1'b0;
        end else if (clear) begin
            id_ex_alu_op     <= 4'd0;
            id_ex_op_a_sel   <= 2'd0;
            id_ex_op_b_sel   <= 1'b0;
            id_ex_res_sel    <= 2'd0;
            id_ex_custom_sel <= 1'b0;
            id_ex_mem_read   <= 1'b0;
            id_ex_mem_write  <= 1'b0;
            id_ex_reg_write  <= 1'b0;
            id_ex_mem_to_reg <= 1'b0;
            id_ex_branch     <= 1'b0;
            id_ex_jump       <= 1'b0;
            id_ex_jalr       <= 1'b0;
            id_ex_uses_rs1   <= 1'b0;
            id_ex_uses_rs2   <= 1'b0;
            id_ex_valid      <= 1'b0;
            id_ex_illegal    <= 1'b0;
        end else begin
            id_ex_alu_op     <= id_alu_op;
            id_ex_op_a_sel   <= id_op_a_sel;
            id_ex_op_b_sel   <= id_op_b_sel;
            id_ex_res_sel    <= id_res_sel;
            id_ex_custom_sel <= id_custom_sel;
            id_ex_mem_read   <= id_mem_read;
            id_ex_mem_write  <= id_mem_write;
            id_ex_reg_write  <= id_reg_write;
            id_ex_mem_to_reg <= id_mem_to_reg;
            id_ex_branch     <= id_branch;
            id_ex_jump       <= id_jump;
            id_ex_jalr       <= id_jalr;
            id_ex_uses_rs1   <= id_uses_rs1;
            id_ex_uses_rs2   <= id_uses_rs2;
            id_ex_valid      <= id_valid;
            id_ex_illegal    <= id_illegal;
        end
    end

    always @(posedge clk_data) begin
        id_ex_pc       <= id_pc;
        id_ex_rs1_data <= id_rs1_data;
        id_ex_rs2_data <= id_rs2_data;
        id_ex_imm      <= id_imm;
        id_ex_rs1      <= id_rs1;
        id_ex_rs2      <= id_rs2;
        id_ex_rd       <= id_rd;
        id_ex_funct3   <= id_funct3;
    end

endmodule
