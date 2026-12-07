`timescale 1ns/1ps
`include "defs.vh"

module decoder (
    input  wire [31:0] instr,
    input  wire        instr_valid,
    output reg  [3:0]  alu_op,
    output reg  [1:0]  op_a_sel,
    output reg         op_b_sel,
    output reg  [2:0]  imm_sel,
    output reg  [1:0]  res_sel,
    output reg         custom_sel,
    output reg         reg_write,
    output reg         mem_read,
    output reg         mem_write,
    output reg         mem_to_reg,
    output reg         branch,
    output reg         jump,
    output reg         jalr,
    output reg         uses_rs1,
    output reg         uses_rs2,
    output reg         valid,
    output reg         illegal
);

    wire [6:0] opcode    = instr[6:0];
    wire [4:0] rd        = instr[11:7];
    wire [2:0] funct3    = instr[14:12];
    wire [4:0] rs2_field = instr[24:20];
    wire [6:0] funct7    = instr[31:25];

    wire f7_base = (funct7 == 7'b0000000);
    wire f7_alt  = (funct7 == 7'b0100000);

    reg [3:0] d_alu_op;
    reg [1:0] d_op_a_sel;
    reg       d_op_b_sel;
    reg [2:0] d_imm_sel;
    reg [1:0] d_res_sel;
    reg       d_custom_sel;
    reg       d_reg_write;
    reg       d_mem_read;
    reg       d_mem_write;
    reg       d_mem_to_reg;
    reg       d_branch;
    reg       d_jump;
    reg       d_jalr;
    reg       d_uses_rs1;
    reg       d_uses_rs2;
    reg       d_illegal;

    always @* begin
        d_alu_op     = `ALU_ADD;
        d_op_a_sel   = `OP_A_RS1;
        d_op_b_sel   = `OP_B_RS2;
        d_imm_sel    = `IMM_I;
        d_res_sel    = `RES_ALU;
        d_custom_sel = `CUSTOM_SADD;
        d_reg_write  = 1'b0;
        d_mem_read   = 1'b0;
        d_mem_write  = 1'b0;
        d_mem_to_reg = 1'b0;
        d_branch     = 1'b0;
        d_jump       = 1'b0;
        d_jalr       = 1'b0;
        d_uses_rs1   = 1'b0;
        d_uses_rs2   = 1'b0;
        d_illegal    = 1'b1;

        case (opcode)
            `OPC_LUI: begin
                d_illegal   = 1'b0;
                d_op_a_sel  = `OP_A_ZERO;
                d_op_b_sel  = `OP_B_IMM;
                d_imm_sel   = `IMM_U;
                d_reg_write = 1'b1;
            end

            `OPC_AUIPC: begin
                d_illegal   = 1'b0;
                d_op_a_sel  = `OP_A_PC;
                d_op_b_sel  = `OP_B_IMM;
                d_imm_sel   = `IMM_U;
                d_reg_write = 1'b1;
            end

            `OPC_JAL: begin
                d_illegal   = 1'b0;
                d_imm_sel   = `IMM_J;
                d_res_sel   = `RES_LINK;
                d_reg_write = 1'b1;
                d_jump      = 1'b1;
            end

            `OPC_JALR: begin
                d_imm_sel   = `IMM_I;
                d_res_sel   = `RES_LINK;
                d_reg_write = 1'b1;
                d_jump      = 1'b1;
                d_jalr      = 1'b1;
                d_uses_rs1  = 1'b1;
                if (funct3 == 3'b000)
                    d_illegal = 1'b0;
            end

            `OPC_BRANCH: begin
                d_imm_sel  = `IMM_B;
                d_branch   = 1'b1;
                d_uses_rs1 = 1'b1;
                d_uses_rs2 = 1'b1;
                case (funct3)
                    `BR_BEQ, `BR_BNE, `BR_BLT, `BR_BGE, `BR_BLTU, `BR_BGEU:
                        d_illegal = 1'b0;
                    default:
                        d_illegal = 1'b1;
                endcase
            end

            `OPC_LOAD: begin
                d_op_b_sel   = `OP_B_IMM;
                d_imm_sel    = `IMM_I;
                d_reg_write  = 1'b1;
                d_mem_read   = 1'b1;
                d_mem_to_reg = 1'b1;
                d_uses_rs1   = 1'b1;
                if (funct3 == 3'b010)
                    d_illegal = 1'b0;
            end

            `OPC_STORE: begin
                d_op_b_sel   = `OP_B_IMM;
                d_imm_sel    = `IMM_S;
                d_mem_write  = 1'b1;
                d_uses_rs1   = 1'b1;
                d_uses_rs2   = 1'b1;
                if (funct3 == 3'b010)
                    d_illegal = 1'b0;
            end

            `OPC_OP_IMM: begin
                d_op_b_sel  = `OP_B_IMM;
                d_imm_sel   = `IMM_I;
                d_reg_write = 1'b1;
                d_uses_rs1  = 1'b1;
                case (funct3)
                    3'b000: begin d_alu_op = `ALU_ADD;  d_illegal = 1'b0; end
                    3'b010: begin d_alu_op = `ALU_SLT;  d_illegal = 1'b0; end
                    3'b011: begin d_alu_op = `ALU_SLTU; d_illegal = 1'b0; end
                    3'b100: begin d_alu_op = `ALU_XOR;  d_illegal = 1'b0; end
                    3'b110: begin d_alu_op = `ALU_OR;   d_illegal = 1'b0; end
                    3'b111: begin d_alu_op = `ALU_AND;  d_illegal = 1'b0; end
                    3'b001: begin
                        d_alu_op = `ALU_SLL;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                    3'b101: begin
                        if (f7_base) begin
                            d_alu_op  = `ALU_SRL;
                            d_illegal = 1'b0;
                        end else if (f7_alt) begin
                            d_alu_op  = `ALU_SRA;
                            d_illegal = 1'b0;
                        end
                    end
                endcase
            end

            `OPC_OP: begin
                d_reg_write = 1'b1;
                d_uses_rs1  = 1'b1;
                d_uses_rs2  = 1'b1;
                case (funct3)
                    3'b000: begin
                        if (f7_base) begin
                            d_alu_op  = `ALU_ADD;
                            d_illegal = 1'b0;
                        end else if (f7_alt) begin
                            d_alu_op  = `ALU_SUB;
                            d_illegal = 1'b0;
                        end
                    end
                    3'b001: begin
                        d_alu_op = `ALU_SLL;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                    3'b010: begin
                        d_alu_op = `ALU_SLT;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                    3'b011: begin
                        d_alu_op = `ALU_SLTU;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                    3'b100: begin
                        d_alu_op = `ALU_XOR;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                    3'b101: begin
                        if (f7_base) begin
                            d_alu_op  = `ALU_SRL;
                            d_illegal = 1'b0;
                        end else if (f7_alt) begin
                            d_alu_op  = `ALU_SRA;
                            d_illegal = 1'b0;
                        end
                    end
                    3'b110: begin
                        d_alu_op = `ALU_OR;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                    3'b111: begin
                        d_alu_op = `ALU_AND;
                        if (f7_base)
                            d_illegal = 1'b0;
                    end
                endcase
            end

            `OPC_CUSTOM0: begin
                d_res_sel   = `RES_CUSTOM;
                d_reg_write = 1'b1;
                d_uses_rs1  = 1'b1;
                if (f7_base && funct3 == 3'b000) begin
                    d_custom_sel = `CUSTOM_SADD;
                    d_uses_rs2   = 1'b1;
                    d_illegal    = 1'b0;
                end else if (f7_base && funct3 == 3'b001 && rs2_field == 5'd0) begin
                    d_custom_sel = `CUSTOM_CPOP;
                    d_illegal    = 1'b0;
                end
            end

            `OPC_MISC_MEM: begin
                if (funct3 == 3'b000)
                    d_illegal = 1'b0;
            end

            `OPC_SYSTEM: begin
                if (instr == 32'h0000_0073 || instr == 32'h0010_0073)
                    d_illegal = 1'b0;
            end

            default: begin
                d_illegal = 1'b1;
            end
        endcase
    end

    always @* begin
        alu_op     = `ALU_ADD;
        op_a_sel   = `OP_A_RS1;
        op_b_sel   = `OP_B_RS2;
        imm_sel    = `IMM_I;
        res_sel    = `RES_ALU;
        custom_sel = `CUSTOM_SADD;
        reg_write  = 1'b0;
        mem_read   = 1'b0;
        mem_write  = 1'b0;
        mem_to_reg = 1'b0;
        branch     = 1'b0;
        jump       = 1'b0;
        jalr       = 1'b0;
        uses_rs1   = 1'b0;
        uses_rs2   = 1'b0;
        valid      = 1'b0;
        illegal    = 1'b0;

        if (instr_valid) begin
            valid = 1'b1;
            if (d_illegal) begin
                illegal = 1'b1;
            end else begin
                alu_op     = d_alu_op;
                op_a_sel   = d_op_a_sel;
                op_b_sel   = d_op_b_sel;
                imm_sel    = d_imm_sel;
                res_sel    = d_res_sel;
                custom_sel = d_custom_sel;
                reg_write  = d_reg_write & (rd != 5'd0);
                mem_read   = d_mem_read;
                mem_write  = d_mem_write;
                mem_to_reg = d_mem_to_reg;
                branch     = d_branch;
                jump       = d_jump;
                jalr       = d_jalr;
                uses_rs1   = d_uses_rs1;
                uses_rs2   = d_uses_rs2;
            end
        end
    end

endmodule
