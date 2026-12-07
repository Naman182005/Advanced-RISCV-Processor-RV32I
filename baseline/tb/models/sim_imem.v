`timescale 1ns/1ps

module sim_imem #(
    parameter DEPTH = 1024,
    parameter [31:0] NOP = 32'h00000013
) (
    input  wire [31:0] addr,
    output wire [31:0] rdata
);

    reg [31:0] mem [0:DEPTH-1];
    integer i;

    initial begin
        for (i = 0; i < DEPTH; i = i + 1)
            mem[i] = NOP;
    end

    wire in_range = (addr[31:2] < DEPTH);

    assign rdata = in_range ? mem[addr[31:2]] : NOP;

endmodule
