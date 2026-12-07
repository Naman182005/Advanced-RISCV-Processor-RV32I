`timescale 1ns/1ps

module register_file (
    input  wire        clk,
    input  wire [4:0]  rs1_addr,
    input  wire [4:0]  rs2_addr,
    output wire [31:0] rs1_data,
    output wire [31:0] rs2_data,
    input  wire [4:0]  rd_addr,
    input  wire [31:0] rd_data,
    input  wire        reg_write,
    input  wire        valid
);

    reg [31:0] regs [1:31];

    wire write_en = reg_write & valid & (rd_addr != 5'd0);

    wire bypass_rs1 = write_en & (rd_addr == rs1_addr);
    wire bypass_rs2 = write_en & (rd_addr == rs2_addr);

    assign rs1_data = (rs1_addr == 5'd0) ? 32'd0 :
                      bypass_rs1         ? rd_data :
                                           regs[rs1_addr];

    assign rs2_data = (rs2_addr == 5'd0) ? 32'd0 :
                      bypass_rs2         ? rd_data :
                                           regs[rs2_addr];

    always @(posedge clk) begin
        if (write_en)
            regs[rd_addr] <= rd_data;
    end

`ifdef SIM_ZERO_REGS
    integer init_idx;
    initial begin
        for (init_idx = 1; init_idx < 32; init_idx = init_idx + 1)
            regs[init_idx] = 32'd0;
    end
`endif

endmodule
