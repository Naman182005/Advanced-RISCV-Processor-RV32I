`timescale 1ns/1ps

module clock_gate (
    input  wire clk,
    input  wire enable,
    input  wire test_enable,
    output wire gclk
);

    reg enable_latched;

`ifndef SYNTHESIS
    initial enable_latched = 1'b0;
`endif

    always @(clk or enable or test_enable) begin
        if (!clk)
            enable_latched = enable | test_enable;
    end

    assign gclk = clk & enable_latched;

endmodule
