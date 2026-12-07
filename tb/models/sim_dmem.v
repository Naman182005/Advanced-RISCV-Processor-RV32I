`timescale 1ns/1ps

module sim_dmem #(
    parameter DEPTH = 1024
) (
    input  wire        clk,
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        re,
    input  wire        we,
    input  wire [3:0]  be,
    output wire [31:0] rdata
);

    reg [31:0] mem [0:DEPTH-1];
    integer i;

    initial begin
        for (i = 0; i < DEPTH; i = i + 1)
            mem[i] = 32'd0;
    end

    wire in_range = (addr[31:2] < DEPTH);

    assign rdata = (re && in_range) ? mem[addr[31:2]] : 32'd0;

    always @(posedge clk) begin
        if (we && in_range) begin
            if (be[0]) mem[addr[31:2]][7:0]   <= wdata[7:0];
            if (be[1]) mem[addr[31:2]][15:8]  <= wdata[15:8];
            if (be[2]) mem[addr[31:2]][23:16] <= wdata[23:16];
            if (be[3]) mem[addr[31:2]][31:24] <= wdata[31:24];
        end
    end

endmodule
