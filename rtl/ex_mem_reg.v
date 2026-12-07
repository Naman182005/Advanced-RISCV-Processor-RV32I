`timescale 1ns/1ps

module ex_mem_reg (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        data_en,
    input  wire [31:0] ex_result,
    input  wire [31:0] ex_store_data,
    input  wire [4:0]  ex_rd,
    input  wire        ex_mem_read,
    input  wire        ex_mem_write,
    input  wire        ex_reg_write,
    input  wire        ex_mem_to_reg,
    input  wire        ex_valid,
    input  wire        ex_illegal,
    output reg  [31:0] ex_mem_result,
    output reg  [31:0] ex_mem_store_data,
    output reg  [4:0]  ex_mem_rd,
    output reg         ex_mem_mem_read,
    output reg         ex_mem_mem_write,
    output reg         ex_mem_reg_write,
    output reg         ex_mem_mem_to_reg,
    output reg         ex_mem_valid,
    output reg         ex_mem_illegal
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ex_mem_mem_read   <= 1'b0;
            ex_mem_mem_write  <= 1'b0;
            ex_mem_reg_write  <= 1'b0;
            ex_mem_mem_to_reg <= 1'b0;
            ex_mem_valid      <= 1'b0;
            ex_mem_illegal    <= 1'b0;
        end else begin
            ex_mem_mem_read   <= ex_mem_read;
            ex_mem_mem_write  <= ex_mem_write;
            ex_mem_reg_write  <= ex_reg_write;
            ex_mem_mem_to_reg <= ex_mem_to_reg;
            ex_mem_valid      <= ex_valid;
            ex_mem_illegal    <= ex_illegal;
        end
    end

    always @(posedge clk) begin
        if (data_en) begin
            ex_mem_result     <= ex_result;
            ex_mem_store_data <= ex_store_data;
            ex_mem_rd         <= ex_rd;
        end
    end

endmodule
