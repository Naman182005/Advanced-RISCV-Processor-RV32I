`timescale 1ns/1ps
`include "defs.vh"

module custom_alu_extension (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire        custom_sel,
    output reg  [31:0] result
);

    wire [32:0] sum33 = {a[31], a} + {b[31], b};
    wire        ovf   = (a[31] == b[31]) && (sum33[31] != a[31]);
    wire [31:0] sadd  = ovf ? (a[31] ? 32'h80000000 : 32'h7FFFFFFF) : sum33[31:0];

    reg  [5:0]  cnt;
    integer     i;

    always @(*) begin
        cnt = 6'd0;
        for (i = 0; i < 32; i = i + 1)
            cnt = cnt + {5'd0, a[i]};
    end

    always @(*) begin
        if (custom_sel == `CUSTOM_CPOP)
            result = {26'd0, cnt};
        else
            result = sadd;
    end

endmodule
