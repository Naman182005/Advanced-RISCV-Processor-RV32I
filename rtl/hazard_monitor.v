`timescale 1ns/1ps
`include "defs.vh"

module hazard_monitor (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       ex_valid,
    input  wire [1:0] ex_fwd_a_sel,
    input  wire [1:0] ex_fwd_b_sel,
    input  wire       ex_branch,
    input  wire       ex_jump,
    input  wire       ex_mispredict,
    input  wire       ex_mem_access,
    input  wire       mem_kill,
    output wire       wb_data_hazard,
    output wire [1:0] wb_fwd_exmem,
    output wire [1:0] wb_fwd_memwb,
    output wire       wb_branch,
    output wire       wb_jump,
    output wire       wb_branch_mispredict,
    output wire       wb_branch_correct,
    output wire       wb_flush,
    output wire       wb_mem_access
);

    wire a_exmem = ex_valid & (ex_fwd_a_sel == `FWD_EXMEM);
    wire b_exmem = ex_valid & (ex_fwd_b_sel == `FWD_EXMEM);
    wire a_memwb = ex_valid & (ex_fwd_a_sel == `FWD_MEMWB);
    wire b_memwb = ex_valid & (ex_fwd_b_sel == `FWD_MEMWB);

    wire [1:0] n_exmem = {1'b0, a_exmem} + {1'b0, b_exmem};
    wire [1:0] n_memwb = {1'b0, a_memwb} + {1'b0, b_memwb};

    wire [11:0] ex_record = {
        ex_valid & ex_mem_access,
        ex_valid & ex_mispredict,
        ex_valid & ex_branch & ~ex_mispredict,
        ex_valid & ex_branch & ex_mispredict,
        ex_valid & ex_jump,
        ex_valid & ex_branch,
        n_memwb,
        n_exmem,
        1'b0,
        a_exmem | b_exmem | a_memwb | b_memwb
    };

    reg [11:0] mem_record;
    reg [11:0] wb_record;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_record <= 12'd0;
            wb_record  <= 12'd0;
        end else begin
            mem_record <= ex_record;
            wb_record  <= mem_kill ? 12'd0 : mem_record;
        end
    end

    assign wb_data_hazard       = wb_record[0];
    assign wb_fwd_exmem         = wb_record[3:2];
    assign wb_fwd_memwb         = wb_record[5:4];
    assign wb_branch            = wb_record[6];
    assign wb_jump              = wb_record[7];
    assign wb_branch_mispredict = wb_record[8];
    assign wb_branch_correct    = wb_record[9];
    assign wb_flush             = wb_record[10];
    assign wb_mem_access        = wb_record[11];

endmodule
