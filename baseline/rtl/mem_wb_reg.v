`timescale 1ns/1ps

module mem_wb_reg (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        data_en,
    input  wire [31:0] mem_result,
    input  wire [31:0] mem_load_data,
    input  wire [4:0]  mem_rd,
    input  wire        mem_reg_write,
    input  wire        mem_mem_to_reg,
    input  wire        mem_valid,
    input  wire        mem_illegal,
    output reg  [31:0] mem_wb_result,
    output reg  [31:0] mem_wb_load_data,
    output reg  [4:0]  mem_wb_rd,
    output reg         mem_wb_reg_write,
    output reg         mem_wb_mem_to_reg,
    output reg         mem_wb_valid,
    output reg         mem_wb_illegal
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_wb_reg_write  <= 1'b0;
            mem_wb_mem_to_reg <= 1'b0;
            mem_wb_valid      <= 1'b0;
            mem_wb_illegal    <= 1'b0;
        end else begin
            mem_wb_reg_write  <= mem_reg_write;
            mem_wb_mem_to_reg <= mem_mem_to_reg;
            mem_wb_valid      <= mem_valid;
            mem_wb_illegal    <= mem_illegal;
        end
    end

    always @(posedge clk) begin
        if (data_en) begin
            mem_wb_result    <= mem_result;
            mem_wb_load_data <= mem_load_data;
            mem_wb_rd        <= mem_rd;
        end
    end

endmodule
