`timescale 1ns/1ps
`include "defs.vh"

module riscv_core #(
    parameter [31:0] RESET_VECTOR = 32'h0000_0000,
    parameter        LOW_POWER    = 1,
    parameter        BPRED         = 0,
    parameter        BP_INDEX_BITS = 4,
    parameter        BP_HIST_BITS  = 0,
    parameter        RF_PARITY     = 1,
    parameter        IMEM_PARITY   = 0,
    parameter        DMEM_PARITY   = 0,
    parameter        HALT_ON_FAULT = 0,
    parameter        EVENT_WIDTH   = 32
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
    output wire [31:0] perf_illegal,
    input  wire        imem_rparity,
    input  wire        dmem_rparity,
    output wire        dmem_wparity,
    output wire        fault_detected,
    output wire        fault_halted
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
    wire        hz_load_use_stall;
    wire        csr_stall;
    wire        pipe_stall;
    wire        halt_now;
    wire        halted;
    wire        stop;
    wire        if_pred_taken;
    wire [31:0] if_pred_target;
    wire        ex_mispredict;
    wire [31:0] ex_correct_pc;
    wire        br_taken;
    wire [31:0] br_target;
    wire        bp_enable;
    wire        iso_enable;
    wire        bubble_gate_enable;
    wire        flush_if_id;
    wire        flush_id_ex;

    wire [31:0] pc;

    program_counter #(.RESET_VECTOR(RESET_VECTOR)) u_pc (
        .clk(clk),
        .rst_n(rst_sync_n),
        .stall(pipe_stall),
        .redirect_taken(redirect_taken | (if_pred_taken & ~pipe_stall)),
        .redirect_pc(redirect_taken ? redirect_pc : if_pred_target),
        .pc(pc)
    );

    assign imem_addr = pc;

    wire [31:0] if_id_pc;
    wire [31:0] if_id_instr;
    wire        if_id_valid;

    if_id_reg u_if_id (
        .clk(clk),
        .rst_n(rst_sync_n),
        .stall(pipe_stall),
        .flush(flush_if_id | stop),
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

    wire d_csr;
    wire d_csr_uses_rs1;

    csr_decoder u_csr_decoder (
        .instr(if_id_instr),
        .instr_valid(if_id_valid),
        .csr_valid(d_csr),
        .csr_uses_rs1(d_csr_uses_rs1)
    );

    wire [1:0] id_res_sel_final   = d_csr ? `RES_CSR : d_res_sel;
    wire       id_reg_write_final = d_reg_write | (d_csr & (d_rd != 5'd0));
    wire       id_uses_rs1_final  = d_uses_rs1 | d_csr_uses_rs1;
    wire       id_illegal_final   = d_illegal & ~d_csr;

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

    wire id_ex_bubble = flush_id_ex | pipe_stall | stop;
    wire id_ex_data_enable = d_valid & ~(bubble_gate_enable & id_ex_bubble);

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
                .enable(id_ex_data_enable),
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
        .id_uses_rs1(id_uses_rs1_final),
        .id_uses_rs2(d_uses_rs2),
        .id_ex_valid(id_ex_valid),
        .id_ex_mem_read(id_ex_mem_read),
        .id_ex_rd(id_ex_rd),
        .redirect_taken(redirect_taken),
        .load_use_hazard(load_use_hazard),
        .load_use_stall(hz_load_use_stall),
        .flush_if_id(flush_if_id),
        .flush_id_ex(flush_id_ex)
    );

    wire ex_mem_valid;

    assign csr_stall      = d_csr & (id_ex_valid | ex_mem_valid) & ~redirect_taken & ~stop;
    assign load_use_stall = hz_load_use_stall & ~stop;
    assign pipe_stall     = load_use_stall | csr_stall | stop;
    assign stop           = halt_now | halted;

    id_ex_reg u_id_ex (
        .clk(clk),
        .clk_data(clk_id_ex_data),
        .rst_n(rst_sync_n),
        .clear(flush_id_ex | pipe_stall),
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
        .id_res_sel(id_res_sel_final),
        .id_custom_sel(d_custom_sel),
        .id_mem_read(d_mem_read),
        .id_mem_write(d_mem_write),
        .id_reg_write(id_reg_write_final),
        .id_mem_to_reg(d_mem_to_reg),
        .id_branch(d_branch),
        .id_jump(d_jump),
        .id_jalr(d_jalr),
        .id_uses_rs1(id_uses_rs1_final),
        .id_uses_rs2(d_uses_rs2),
        .id_valid(d_valid),
        .id_illegal(id_illegal_final),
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

    wire iso_on = (LOW_POWER != 0) & iso_enable;

    wire alu_active    = id_ex_valid & (id_ex_res_sel == `RES_ALU);
    wire custom_active = id_ex_valid & (id_ex_res_sel == `RES_CUSTOM);
    wire branch_active = id_ex_valid & (id_ex_branch | id_ex_jalr);

    wire [31:0] alu_a_iso     = iso_on ? (alu_a & {32{alu_active}}) : alu_a;
    wire [31:0] alu_b_iso     = iso_on ? (alu_b & {32{alu_active}}) : alu_b;
    wire [31:0] custom_a_iso  = iso_on ? (rs1_fwd & {32{custom_active}}) : rs1_fwd;
    wire [31:0] custom_b_iso  = iso_on ? (rs2_fwd & {32{custom_active}}) : rs2_fwd;
    wire [31:0] branch_a_iso  = iso_on ? (rs1_fwd & {32{branch_active}}) : rs1_fwd;
    wire [31:0] branch_b_iso  = iso_on ? (rs2_fwd & {32{branch_active}}) : rs2_fwd;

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

    wire [31:0] csr_rdata;

    reg [31:0] ex_result;

    always @(*) begin
        case (id_ex_res_sel)
            `RES_CSR:    ex_result = csr_rdata;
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
        .redirect_taken(br_taken),
        .redirect_pc(br_target)
    );

    generate
        if (BPRED != 0) begin : g_bpred
            branch_predictor #(.INDEX_BITS(BP_INDEX_BITS), .HIST_BITS(BP_HIST_BITS)) u_bpred (
                .clk(clk),
                .rst_n(rst_sync_n),
                .enable(bp_enable),
                .if_pc(pc),
                .stall(pipe_stall),
                .flush(flush_if_id | stop),
                .ex_valid(id_ex_valid & ~stop),
                .ex_branch(id_ex_branch),
                .ex_jump(id_ex_jump),
                .ex_taken(br_taken),
                .ex_target(br_target),
                .ex_pc(id_ex_pc),
                .if_pred_taken(if_pred_taken),
                .if_pred_target(if_pred_target),
                .ex_mispredict(ex_mispredict),
                .ex_correct_pc(ex_correct_pc)
            );
        end else begin : g_static
            assign if_pred_taken  = 1'b0;
            assign if_pred_target = 32'd0;
            assign ex_mispredict  = br_taken;
            assign ex_correct_pc  = br_target;
        end
    endgenerate

    assign redirect_taken = ex_mispredict & ~stop;
    assign redirect_pc    = ex_correct_pc;

    wire        ex_csr_access = id_ex_valid & (id_ex_res_sel == `RES_CSR) & ~stop;
    wire [4:0]  counter_index;
    wire [63:0] counter_value;
    wire [2:0]  fault_status;
    wire [31:0] fault_pc;
    wire [18:0] count_inhibit;
    wire        monitor_clear;
    wire [3:0]  fault_ctrl;
    wire [2:0]  fault_status_clear;
    wire        ex_fault;

    csr_file #(
        .BPRED(BPRED), .BP_INDEX_BITS(BP_INDEX_BITS), .BP_HIST_BITS(BP_HIST_BITS),
        .LOW_POWER(LOW_POWER), .RF_PARITY(RF_PARITY), .IMEM_PARITY(IMEM_PARITY),
        .DMEM_PARITY(DMEM_PARITY), .HALT_ON_FAULT(HALT_ON_FAULT)
    ) u_csr (
        .clk(clk),
        .rst_n(rst_sync_n),
        .access(ex_csr_access),
        .write_block(ex_fault & fault_ctrl[3]),
        .addr(id_ex_imm[11:0]),
        .funct3(id_ex_funct3),
        .src_field(id_ex_rs1),
        .rs1_value(rs1_fwd),
        .rdata(csr_rdata),
        .counter_index(counter_index),
        .counter_value(counter_value),
        .fault_status(fault_status),
        .fault_pc(fault_pc),
        .halted(halted),
        .count_inhibit(count_inhibit),
        .monitor_clear(monitor_clear),
        .bp_enable(bp_enable),
        .iso_enable(iso_enable),
        .bubble_gate_enable(bubble_gate_enable),
        .fault_ctrl(fault_ctrl),
        .fault_status_clear(fault_status_clear)
    );

    wire d_rs1_error;
    wire d_rs2_error;
    wire mem_carried_fault;
    wire mem_fault;

    regfile_parity u_rf_parity (
        .clk(clk),
        .rst_n(rst_sync_n),
        .write_en(regfile_write_enable),
        .rd_addr(mem_wb_rd),
        .rd_data(wb_data),
        .rs1_addr(d_rs1),
        .rs1_data(d_rs1_data),
        .rs2_addr(d_rs2),
        .rs2_data(d_rs2_data),
        .rs1_error(d_rs1_error),
        .rs2_error(d_rs2_error)
    );

    wire if_imem_error = (IMEM_PARITY != 0) & fault_ctrl[1] & ((^imem_rdata) ^ imem_rparity);
    wire mem_dmem_error = (DMEM_PARITY != 0) & fault_ctrl[2] & ex_mem_mem_read &
                          ((^dmem_rdata) ^ dmem_rparity);

    fault_unit u_fault (
        .clk(clk),
        .rst_n(rst_sync_n),
        .halt_enable(fault_ctrl[3]),
        .if_imem_error(if_imem_error),
        .stall(pipe_stall),
        .flush(flush_if_id | stop),
        .id_valid(d_valid),
        .id_rs1_error(fault_ctrl[0] & id_uses_rs1_final & d_rs1_error),
        .id_rs2_error(fault_ctrl[0] & d_uses_rs2 & d_rs2_error),
        .ex_valid(id_ex_valid),
        .ex_rs1_from_regfile(fwd_a_sel == `FWD_REGFILE),
        .ex_rs2_from_regfile(fwd_b_sel == `FWD_REGFILE),
        .ex_pc(id_ex_pc),
        .mem_valid(ex_mem_valid),
        .mem_dmem_error(mem_dmem_error),
        .status_clear(fault_status_clear),
        .ex_fault(ex_fault),
        .mem_carried_fault(mem_carried_fault),
        .mem_fault(mem_fault),
        .halt_now(halt_now),
        .halted(halted),
        .status(fault_status),
        .fault_pc(fault_pc)
    );

    assign fault_detected = (fault_status != 3'b000);
    assign fault_halted   = halted;

    ex_mem_reg u_ex_mem (
        .clk(clk),
        .rst_n(rst_sync_n),
        .data_en((LOW_POWER != 0) ? (id_ex_valid & ~stop) : 1'b1),
        .ex_result(ex_result),
        .ex_store_data(rs2_fwd),
        .ex_rd(id_ex_rd),
        .ex_mem_read(id_ex_mem_read & ~stop),
        .ex_mem_write(id_ex_mem_write & ~stop),
        .ex_reg_write(id_ex_reg_write & ~stop),
        .ex_mem_to_reg(id_ex_mem_to_reg & ~stop),
        .ex_valid(id_ex_valid & ~stop),
        .ex_illegal(id_ex_illegal & ~stop),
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

    assign dmem_we    = ex_mem_valid & ex_mem_mem_write & ~(mem_carried_fault & fault_ctrl[3]);
    assign dmem_wparity = ^ex_mem_store_data;
    assign dmem_be    = 4'b1111;

    mem_wb_reg u_mem_wb (
        .clk(clk),
        .rst_n(rst_sync_n),
        .data_en((LOW_POWER != 0) ? ex_mem_valid : 1'b1),
        .mem_result(ex_mem_result),
        .mem_load_data(dmem_rdata),
        .mem_rd(ex_mem_rd),
        .mem_reg_write(ex_mem_reg_write & ~halt_now),
        .mem_mem_to_reg(ex_mem_mem_to_reg),
        .mem_valid(ex_mem_valid & ~halt_now),
        .mem_illegal(ex_mem_illegal & ~halt_now),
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

    wire       wb_data_hazard;
    wire [1:0] wb_fwd_exmem;
    wire [1:0] wb_fwd_memwb;
    wire       wb_branch;
    wire       wb_jump;
    wire       wb_branch_mispredict;
    wire       wb_branch_correct;
    wire       wb_flush;
    wire       wb_mem_access;

    hazard_monitor u_hazard_monitor (
        .clk(clk),
        .rst_n(rst_sync_n),
        .ex_valid(id_ex_valid & ~stop),
        .ex_fwd_a_sel(fwd_a_sel),
        .ex_fwd_b_sel(fwd_b_sel),
        .ex_branch(id_ex_branch),
        .ex_jump(id_ex_jump),
        .ex_mispredict(ex_mispredict),
        .ex_mem_access(id_ex_mem_read | id_ex_mem_write),
        .mem_kill(halt_now),
        .wb_data_hazard(wb_data_hazard),
        .wb_fwd_exmem(wb_fwd_exmem),
        .wb_fwd_memwb(wb_fwd_memwb),
        .wb_branch(wb_branch),
        .wb_jump(wb_jump),
        .wb_branch_mispredict(wb_branch_mispredict),
        .wb_branch_correct(wb_branch_correct),
        .wb_flush(wb_flush),
        .wb_mem_access(wb_mem_access)
    );

    perf_monitor #(.EVENT_WIDTH(EVENT_WIDTH)) u_monitor (
        .clk(clk),
        .rst_n(rst_sync_n),
        .clear(monitor_clear),
        .inhibit(count_inhibit),
        .ev_retire(retire),
        .ev_stall((load_use_stall | csr_stall) & ~stop),
        .ev_data_hazard(wb_data_hazard),
        .ev_control(wb_branch | wb_jump),
        .ev_branch(wb_branch),
        .ev_mispredict(wb_branch_mispredict),
        .ev_load_use(load_use_stall),
        .ev_flush(wb_flush),
        .ev_mem_access(wb_mem_access),
        .ev_fault(mem_fault & ~halted),
        .ev_exception(illegal_instr),
        .ev_fwd_exmem(wb_fwd_exmem),
        .ev_fwd_memwb(wb_fwd_memwb),
        .ev_jump(wb_jump),
        .ev_correct(wb_branch_correct),
        .ev_ex_idle(~id_ex_valid),
        .ev_rf_write(regfile_write_enable),
        .read_index(counter_index),
        .read_value(counter_value)
    );

endmodule
