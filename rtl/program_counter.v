`timescale 1ns/1ps

module program_counter #(
    parameter [31:0] RESET_VECTOR = 32'h0000_0000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        stall,
    input  wire        redirect_taken,
    input  wire [31:0] redirect_pc,
    output reg  [31:0] pc
);

    reg [31:0] next_pc;

    always @* begin
        if (redirect_taken)
            next_pc = redirect_pc;
        else if (stall)
            next_pc = pc;
        else
            next_pc = pc + 32'd4;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            pc <= RESET_VECTOR;
        else
            pc <= next_pc;
    end

endmodule
