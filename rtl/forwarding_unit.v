`timescale 1ns/1ps
`include "defs.vh"

module forwarding_unit (
    input  wire [4:0] id_ex_rs1,
    input  wire [4:0] id_ex_rs2,
    input  wire       id_ex_uses_rs1,
    input  wire       id_ex_uses_rs2,
    input  wire [4:0] ex_mem_rd,
    input  wire       ex_mem_reg_write,
    input  wire       ex_mem_valid,
    input  wire       ex_mem_mem_read,
    input  wire [4:0] mem_wb_rd,
    input  wire       mem_wb_reg_write,
    input  wire       mem_wb_valid,
    output reg  [1:0] fwd_a_sel,
    output reg  [1:0] fwd_b_sel
);

    wire ex_mem_can_forward = ex_mem_valid & ex_mem_reg_write & ~ex_mem_mem_read & (ex_mem_rd != 5'd0);
    wire mem_wb_can_forward = mem_wb_valid & mem_wb_reg_write & (mem_wb_rd != 5'd0);

    always @* begin
        if (id_ex_uses_rs1 && ex_mem_can_forward && ex_mem_rd == id_ex_rs1)
            fwd_a_sel = `FWD_EXMEM;
        else if (id_ex_uses_rs1 && mem_wb_can_forward && mem_wb_rd == id_ex_rs1)
            fwd_a_sel = `FWD_MEMWB;
        else
            fwd_a_sel = `FWD_REGFILE;
    end

    always @* begin
        if (id_ex_uses_rs2 && ex_mem_can_forward && ex_mem_rd == id_ex_rs2)
            fwd_b_sel = `FWD_EXMEM;
        else if (id_ex_uses_rs2 && mem_wb_can_forward && mem_wb_rd == id_ex_rs2)
            fwd_b_sel = `FWD_MEMWB;
        else
            fwd_b_sel = `FWD_REGFILE;
    end

endmodule
