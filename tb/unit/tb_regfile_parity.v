`timescale 1ns/1ps

module tb_regfile_parity;

    reg         clk;
    reg         rst_n;
    reg         write_en;
    reg  [4:0]  rd_addr;
    reg  [31:0] rd_data;
    reg  [4:0]  rs1_addr;
    reg  [31:0] rs1_data;
    reg  [4:0]  rs2_addr;
    reg  [31:0] rs2_data;
    wire        rs1_error;
    wire        rs2_error;

    regfile_parity dut (
        .clk(clk), .rst_n(rst_n), .write_en(write_en), .rd_addr(rd_addr), .rd_data(rd_data),
        .rs1_addr(rs1_addr), .rs1_data(rs1_data), .rs2_addr(rs2_addr), .rs2_data(rs2_data),
        .rs1_error(rs1_error), .rs2_error(rs2_error)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "check.vh"

    reg [31:0] value [0:31];
    integer r;
    integer b;
    integer seed;

    initial begin
        checks = 0;
        failures = 0;
        seed = 21;
        write_en = 0;
        rd_addr = 0;
        rd_data = 0;
        rs1_addr = 0;
        rs1_data = 0;
        rs2_addr = 0;
        rs2_data = 0;
        rst_n = 1'b0;
        repeat (2) @(negedge clk);
        rst_n = 1'b1;

        for (r = 0; r < 32; r = r + 1) begin
            rs1_addr = r;
            rs1_data = 32'h1;
            #1;
            check(!rs1_error, "unwritten register ignored");
        end

        for (r = 1; r < 32; r = r + 1) begin
            @(negedge clk);
            value[r] = $random(seed);
            write_en = 1;
            rd_addr = r;
            rd_data = value[r];
        end
        @(negedge clk);
        write_en = 0;

        for (r = 1; r < 32; r = r + 1) begin
            rs1_addr = r;
            rs2_addr = r;
            rs1_data = value[r];
            rs2_data = value[r];
            #1;
            check(!rs1_error && !rs2_error, "clean read");
            for (b = 0; b < 32; b = b + 1) begin
                rs1_data = value[r] ^ (32'd1 << b);
                rs2_data = value[r] ^ (32'd1 << ((b + 7) % 32));
                #1;
                check(rs1_error, "single-bit error on port 1");
                check(rs2_error, "single-bit error on port 2");
            end

            rs1_data = value[r] ^ 32'h3;
            #1;
            check(!rs1_error, "double-bit error is not detected");
        end

        rs1_addr = 0;
        rs1_data = 32'h1;
        #1;
        check(!rs1_error, "x0 ignored");
        write_en = 1;
        rd_addr = 5;
        rd_data = ~value[5];
        rs1_addr = 5;
        rs1_data = value[5] ^ 32'h1;
        #1;
        check(!rs1_error, "bypassed read ignored");
        write_en = 0;

        rst_n = 1'b0;
        #1;
        check(!rs1_error, "reset forgets written flags");

        $display("[tb_regfile_parity] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
