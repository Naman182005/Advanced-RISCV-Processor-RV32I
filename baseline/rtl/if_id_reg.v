`timescale 1ns/1ps

module if_id_reg (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        stall,
    input  wire        flush,
    input  wire [31:0] if_pc,
    input  wire [31:0] if_instr,
    output reg  [31:0] if_id_pc,
    output reg  [31:0] if_id_instr,
    output reg         if_id_valid
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            if_id_valid <= 1'b0;
        else if (flush)
            if_id_valid <= 1'b0;
        else if (!stall)
            if_id_valid <= 1'b1;
    end

    always @(posedge clk) begin
        if (!stall) begin
            if_id_pc    <= if_pc;
            if_id_instr <= if_instr;
        end
    end

endmodule
