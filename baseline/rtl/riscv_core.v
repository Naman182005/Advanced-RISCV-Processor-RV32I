`timescale 1ns/1ps
`include "defs.vh"

module riscv_core #(
    parameter [31:0] RESET_VECTOR = 32'h0000_0000,
    parameter        LOW_POWER    = 1
) (
    input  wire        clk,
    input  wire        rst_n,
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    output wire        dmem_re,
    output wire        dmem_we,
    output wire [3:0]  dmem_be,
    input  wire [31:0] dmem_rdata,
    output wire        retire,
    output wire        illegal_instr,
    output wire        commit_reg_write,
    output wire [4:0]  commit_rd,
    output wire [31:0] commit_wdata,
    output wire [31:0] perf_cycles,
    output wire [31:0] perf_instret,
    output wire [31:0] perf_load_use_stalls,
    output wire [31:0] perf_redirects,
    output wire [31:0] perf_illegal
);

    wire rst_sync_n;

    reset_sync u_reset_sync (
        .clk(clk),
        .rst_n(rst_n),
        .rst_sync_n(rst_sync_n)
    );

    wire        redirect_taken;
    wire [31:0] redirect_pc;
    wire        load_use_hazard;
    wire        load_use_stall;
    wire        flush_if_id;
    wire        flush_id_ex;

    wire [31:0] pc;

    program_counter #(.RESET_VECTOR(RESET_VECTOR)) u_pc (
        .clk(clk),
        .rst_n(rst_sync_n),
        .stall(load_use_stall),
        .redirect_taken(redirect_taken),
        .redirect_pc(redirect_pc),
        .pc(pc)
    );

    assign imem_addr = pc;

    wire [31:0] if_id_pc;
    wire [31:0] if_id_instr;
    wire        if_id_valid;

    if_id_reg u_if_id (
        .clk(clk),
        .rst_n(rst_sync_n),
        .stall(load_use_stall),
        .flush(flush_if_id),
        .if_pc(pc),
        .if_instr(imem_rdata),
        .if_id_pc(if_id_pc),
        .if_id_instr(if_id_instr),
        .if_id_valid(if_id_valid)
    );

    wire [3:0]  d_alu_op;
    wire [1:0]  d_op_a_sel;
    wire        d_op_b_sel;
    wire [2:0]  d_imm_sel;
    wire [1:0]  d_res_sel;
    wire        d_custom_sel;
    wire        d_reg_write;
    wire        d_mem_read;
    wire        d_mem_write;
    wire        d_mem_to_reg;
    wire        d_branch;
    wire        d_jump;
    wire        d_jalr;
    wire        d_uses_rs1;
    wire        d_uses_rs2;
    wire        d_valid;
    wire        d_illegal;

    decoder u_decoder (
        .instr(if_id_instr),
        .instr_valid(if_id_valid),
        .alu_op(d_alu_op),
        .op_a_sel(d_op_a_sel),
        .op_b_sel(d_op_b_sel),
        .imm_sel(d_imm_sel),
        .res_sel(d_res_sel),
        .custom_sel(d_custom_sel),
        .reg_write(d_reg_write),
        .mem_read(d_mem_read),
        .mem_write(d_mem_write),
        .mem_to_reg(d_mem_to_reg),
        .branch(d_branch),
        .jump(d_jump),
        .jalr(d_jalr),
        .uses_rs1(d_uses_rs1),
        .uses_rs2(d_uses_rs2),
        .valid(d_valid),
        .illegal(d_illegal)
    );

    wire [31:0] d_imm;

    immediate_generator u_immgen (
        .instr(if_id_instr),
        .imm_sel(d_imm_sel),
        .imm(d_imm)
    );

    wire [4:0] d_rs1 = if_id_instr[19:15];
    wire [4:0] d_rs2 = if_id_instr[24:20];
    wire [4:0] d_rd  = if_id_instr[11:7];

    wire [31:0] d_rs1_data;
    wire [31:0] d_rs2_data;

    wire [4:0]  mem_wb_rd;
    wire        mem_wb_reg_write;
    wire        mem_wb_valid;
    wire        mem_wb_illegal;
    wire        mem_wb_mem_to_reg;
    wire [31:0] mem_wb_result;
    wire [31:0] mem_wb_load_data;

    wire [31:0] wb_data = mem_wb_mem_to_reg ? mem_wb_load_data : mem_wb_result;

    wire regfile_write_enable = mem_wb_valid & mem_wb_reg_write & (mem_wb_rd != 5'd0);

    wire clk_regfile;
    wire clk_id_ex_data;

    generate
        if (LOW_POWER != 0) begin : g_clock_gating
            clock_gate u_regfile_clock_gate (
                .clk(clk),
                .enable(regfile_write_enable),
                .test_enable(1'b0),
                .gclk(clk_regfile)
            );
            clock_gate u_id_ex_clock_gate (
                .clk(clk),
                .enable(d_valid),
                .test_enable(1'b0),
                .gclk(clk_id_ex_data)
            );
        end else begin : g_no_clock_gating
            assign clk_regfile    = clk;
            assign clk_id_ex_data = clk;
        end
    endgenerate

    register_file u_regfile (
        .clk(clk_regfile),
        .rs1_addr(d_rs1),
        .rs2_addr(d_rs2),
        .rs1_data(d_rs1_data),
        .rs2_data(d_rs2_data),
        .rd_addr(mem_wb_rd),
        .rd_data(wb_data),
        .reg_write(mem_wb_reg_write),
        .valid(mem_wb_valid)
    );

    wire [31:0] id_ex_pc;
    wire [31:0] id_ex_rs1_data;
    wire [31:0] id_ex_rs2_data;
    wire [31:0] id_ex_imm;
    wire [4:0]  id_ex_rs1;
    wire [4:0]  id_ex_rs2;
    wire [4:0]  id_ex_rd;
    wire [2:0]  id_ex_funct3;
    wire [3:0]  id_ex_alu_op;
    wire [1:0]  id_ex_op_a_sel;
    wire        id_ex_op_b_sel;
    wire [1:0]  id_ex_res_sel;
    wire        id_ex_custom_sel;
    wire        id_ex_mem_read;
    wire        id_ex_mem_write;
    wire        id_ex_reg_write;
    wire        id_ex_mem_to_reg;
    wire        id_ex_branch;
    wire        id_ex_jump;
    wire        id_ex_jalr;
    wire        id_ex_uses_rs1;
    wire        id_ex_uses_rs2;
    wire        id_ex_valid;
    wire        id_ex_illegal;

    hazard_detection_unit u_hazard (
        .id_valid(d_valid),
        .id_rs1(d_rs1),
        .id_rs2(d_rs2),
        .id_uses_rs1(d_uses_rs1),
        .id_uses_rs2(d_uses_rs2),
        .id_ex_valid(id_ex_valid),
        .id_ex_mem_read(id_ex_mem_read),
        .id_ex_rd(id_ex_rd),
        .redirect_taken(redirect_taken),
        .load_use_hazard(load_use_hazard),
        .load_use_stall(load_use_stall),
        .flush_if_id(flush_if_id),
        .flush_id_ex(flush_id_ex)
    );

    id_ex_reg u_id_ex (
        .clk(clk),
        .clk_data(clk_id_ex_data),
        .rst_n(rst_sync_n),
        .clear(flush_id_ex | load_use_stall),
        .id_pc(if_id_pc),
        .id_rs1_data(d_rs1_data),
        .id_rs2_data(d_rs2_data),
        .id_imm(d_imm),
        .id_rs1(d_rs1),
        .id_rs2(d_rs2),
        .id_rd(d_rd),
        .id_funct3(if_id_instr[14:12]),
        .id_alu_op(d_alu_op),
        .id_op_a_sel(d_op_a_sel),
        .id_op_b_sel(d_op_b_sel),
        .id_res_sel(d_res_sel),
        .id_custom_sel(d_custom_sel),
        .id_mem_read(d_mem_read),
        .id_mem_write(d_mem_write),
        .id_reg_write(d_reg_write),
        .id_mem_to_reg(d_mem_to_reg),
        .id_branch(d_branch),
        .id_jump(d_jump),
        .id_jalr(d_jalr),
        .id_uses_rs1(d_uses_rs1),
        .id_uses_rs2(d_uses_rs2),
        .id_valid(d_valid),
        .id_illegal(d_illegal),
        .id_ex_pc(id_ex_pc),
        .id_ex_rs1_data(id_ex_rs1_data),
        .id_ex_rs2_data(id_ex_rs2_data),
        .id_ex_imm(id_ex_imm),
        .id_ex_rs1(id_ex_rs1),
        .id_ex_rs2(id_ex_rs2),
        .id_ex_rd(id_ex_rd),
        .id_ex_funct3(id_ex_funct3),
        .id_ex_alu_op(id_ex_alu_op),
        .id_ex_op_a_sel(id_ex_op_a_sel),
        .id_ex_op_b_sel(id_ex_op_b_sel),
        .id_ex_res_sel(id_ex_res_sel),
        .id_ex_custom_sel(id_ex_custom_sel),
        .id_ex_mem_read(id_ex_mem_read),
        .id_ex_mem_write(id_ex_mem_write),
        .id_ex_reg_write(id_ex_reg_write),
        .id_ex_mem_to_reg(id_ex_mem_to_reg),
        .id_ex_branch(id_ex_branch),
        .id_ex_jump(id_ex_jump),
        .id_ex_jalr(id_ex_jalr),
        .id_ex_uses_rs1(id_ex_uses_rs1),
        .id_ex_uses_rs2(id_ex_uses_rs2),
        .id_ex_valid(id_ex_valid),
        .id_ex_illegal(id_ex_illegal)
    );

    wire [4:0]  ex_mem_rd;
    wire        ex_mem_reg_write;
    wire        ex_mem_valid;
    wire        ex_mem_mem_read;
    wire        ex_mem_mem_write;
    wire        ex_mem_mem_to_reg;
    wire        ex_mem_illegal;
    wire [31:0] ex_mem_result;
    wire [31:0] ex_mem_store_data;

    wire [1:0] fwd_a_sel;
    wire [1:0] fwd_b_sel;

    forwarding_unit u_fwd (
        .id_ex_rs1(id_ex_rs1),
        .id_ex_rs2(id_ex_rs2),
        .id_ex_uses_rs1(id_ex_uses_rs1),
        .id_ex_uses_rs2(id_ex_uses_rs2),
        .ex_mem_rd(ex_mem_rd),
        .ex_mem_reg_write(ex_mem_reg_write),
        .ex_mem_valid(ex_mem_valid),
        .ex_mem_mem_read(ex_mem_mem_read),
        .mem_wb_rd(mem_wb_rd),
        .mem_wb_reg_write(mem_wb_reg_write),
        .mem_wb_valid(mem_wb_valid),
        .fwd_a_sel(fwd_a_sel),
        .fwd_b_sel(fwd_b_sel)
    );

    reg [31:0] rs1_fwd;
    reg [31:0] rs2_fwd;

    always @(*) begin
        case (fwd_a_sel)
            `FWD_EXMEM: rs1_fwd = ex_mem_result;
            `FWD_MEMWB: rs1_fwd = wb_data;
            default:    rs1_fwd = id_ex_rs1_data;
        endcase
    end

    always @(*) begin
        case (fwd_b_sel)
            `FWD_EXMEM: rs2_fwd = ex_mem_result;
            `FWD_MEMWB: rs2_fwd = wb_data;
            default:    rs2_fwd = id_ex_rs2_data;
        endcase
    end

    reg [31:0] alu_a;

    always @(*) begin
        case (id_ex_op_a_sel)
            `OP_A_PC:   alu_a = id_ex_pc;
            `OP_A_ZERO: alu_a = 32'd0;
            default:    alu_a = rs1_fwd;
        endcase
    end

    wire [31:0] alu_b = (id_ex_op_b_sel == `OP_B_IMM) ? id_ex_imm : rs2_fwd;

    wire alu_active    = id_ex_valid & (id_ex_res_sel == `RES_ALU);
    wire custom_active = id_ex_valid & (id_ex_res_sel == `RES_CUSTOM);
    wire branch_active = id_ex_valid & (id_ex_branch | id_ex_jalr);

    wire [31:0] alu_a_iso     = (LOW_POWER != 0) ? (alu_a & {32{alu_active}})    : alu_a;
    wire [31:0] alu_b_iso     = (LOW_POWER != 0) ? (alu_b & {32{alu_active}})    : alu_b;
    wire [31:0] custom_a_iso  = (LOW_POWER != 0) ? (rs1_fwd & {32{custom_active}}) : rs1_fwd;
    wire [31:0] custom_b_iso  = (LOW_POWER != 0) ? (rs2_fwd & {32{custom_active}}) : rs2_fwd;
    wire [31:0] branch_a_iso  = (LOW_POWER != 0) ? (rs1_fwd & {32{branch_active}}) : rs1_fwd;
    wire [31:0] branch_b_iso  = (LOW_POWER != 0) ? (rs2_fwd & {32{branch_active}}) : rs2_fwd;

    wire [31:0] alu_result;

    alu u_alu (
        .a(alu_a_iso),
        .b(alu_b_iso),
        .alu_op(id_ex_alu_op),
        .result(alu_result)
    );

    wire [31:0] custom_result;

    custom_alu_extension u_custom (
        .a(custom_a_iso),
        .b(custom_b_iso),
        .custom_sel(id_ex_custom_sel),
        .result(custom_result)
    );

    wire [31:0] link_value = id_ex_pc + 32'd4;

    reg [31:0] ex_result;

    always @(*) begin
        case (id_ex_res_sel)
            `RES_CUSTOM: ex_result = custom_result;
            `RES_LINK:   ex_result = link_value;
            default:     ex_result = alu_result;
        endcase
    end

    branch_unit u_branch (
        .valid(id_ex_valid),
        .branch(id_ex_branch),
        .jump(id_ex_jump),
        .jalr(id_ex_jalr),
        .funct3(id_ex_funct3),
        .pc(id_ex_pc),
        .imm(id_ex_imm),
        .rs1(branch_a_iso),
        .rs2(branch_b_iso),
        .redirect_taken(redirect_taken),
        .redirect_pc(redirect_pc)
    );

    ex_mem_reg u_ex_mem (
        .clk(clk),
        .rst_n(rst_sync_n),
        .data_en((LOW_POWER != 0) ? id_ex_valid : 1'b1),
        .ex_result(ex_result),
        .ex_store_data(rs2_fwd),
        .ex_rd(id_ex_rd),
        .ex_mem_read(id_ex_mem_read),
        .ex_mem_write(id_ex_mem_write),
        .ex_reg_write(id_ex_reg_write),
        .ex_mem_to_reg(id_ex_mem_to_reg),
        .ex_valid(id_ex_valid),
        .ex_illegal(id_ex_illegal),
        .ex_mem_result(ex_mem_result),
        .ex_mem_store_data(ex_mem_store_data),
        .ex_mem_rd(ex_mem_rd),
        .ex_mem_mem_read(ex_mem_mem_read),
        .ex_mem_mem_write(ex_mem_mem_write),
        .ex_mem_reg_write(ex_mem_reg_write),
        .ex_mem_mem_to_reg(ex_mem_mem_to_reg),
        .ex_mem_valid(ex_mem_valid),
        .ex_mem_illegal(ex_mem_illegal)
    );

    assign dmem_addr  = ex_mem_result;
    assign dmem_wdata = ex_mem_store_data;
    assign dmem_re    = ex_mem_valid & ex_mem_mem_read;
    assign dmem_we    = ex_mem_valid & ex_mem_mem_write;
    assign dmem_be    = 4'b1111;

    mem_wb_reg u_mem_wb (
        .clk(clk),
        .rst_n(rst_sync_n),
        .data_en((LOW_POWER != 0) ? ex_mem_valid : 1'b1),
        .mem_result(ex_mem_result),
        .mem_load_data(dmem_rdata),
        .mem_rd(ex_mem_rd),
        .mem_reg_write(ex_mem_reg_write),
        .mem_mem_to_reg(ex_mem_mem_to_reg),
        .mem_valid(ex_mem_valid),
        .mem_illegal(ex_mem_illegal),
        .mem_wb_result(mem_wb_result),
        .mem_wb_load_data(mem_wb_load_data),
        .mem_wb_rd(mem_wb_rd),
        .mem_wb_reg_write(mem_wb_reg_write),
        .mem_wb_mem_to_reg(mem_wb_mem_to_reg),
        .mem_wb_valid(mem_wb_valid),
        .mem_wb_illegal(mem_wb_illegal)
    );

    assign retire           = mem_wb_valid & ~mem_wb_illegal;
    assign illegal_instr    = mem_wb_valid & mem_wb_illegal;
    assign commit_reg_write = retire & mem_wb_reg_write & (mem_wb_rd != 5'd0);
    assign commit_rd        = mem_wb_rd;
    assign commit_wdata     = wb_data;

    perf_counters u_perf (
        .clk(clk),
        .rst_n(rst_sync_n),
        .retire(retire),
        .illegal_instr(illegal_instr),
        .load_use_stall(load_use_stall),
        .redirect_taken(redirect_taken),
        .cycle_count(perf_cycles),
        .instret_count(perf_instret),
        .load_use_stall_count(perf_load_use_stalls),
        .redirect_count(perf_redirects),
        .illegal_count(perf_illegal)
    );

endmodule
