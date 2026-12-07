`timescale 1ns/1ps

module regfile_parity (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        write_en,
    input  wire [4:0]  rd_addr,
    input  wire [31:0] rd_data,
    input  wire [4:0]  rs1_addr,
    input  wire [31:0] rs1_data,
    input  wire [4:0]  rs2_addr,
    input  wire [31:0] rs2_data,
    output wire        rs1_error,
    output wire        rs2_error
);

    reg [31:0] written;
    reg [31:0] parity;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            written <= 32'd0;
        else if (write_en)
            written[rd_addr] <= 1'b1;
    end

    always @(posedge clk) begin
        if (write_en)
            parity[rd_addr] <= ^rd_data;
    end

    wire rs1_checked = written[rs1_addr] & (rs1_addr != 5'd0) & ~(write_en & (rd_addr == rs1_addr));
    wire rs2_checked = written[rs2_addr] & (rs2_addr != 5'd0) & ~(write_en & (rd_addr == rs2_addr));

    assign rs1_error = rs1_checked ? ((^rs1_data) ^ parity[rs1_addr]) : 1'b0;
    assign rs2_error = rs2_checked ? ((^rs2_data) ^ parity[rs2_addr]) : 1'b0;

endmodule
