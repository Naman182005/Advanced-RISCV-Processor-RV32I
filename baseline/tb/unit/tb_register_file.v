`timescale 1ns/1ps

module tb_register_file;

    reg         clk;
    reg  [4:0]  rs1_addr;
    reg  [4:0]  rs2_addr;
    reg  [4:0]  rd_addr;
    reg  [31:0] rd_data;
    reg         reg_write;
    reg         valid;
    wire [31:0] rs1_data;
    wire [31:0] rs2_data;

    integer checks;
    integer failures;
    integer i;
    integer seed;

    reg [31:0] model [0:31];
    reg [31:0] r_a;
    reg [31:0] r_b;
    reg [31:0] r_c;
    reg [31:0] r_d;
    reg [31:0] exp1;
    reg [31:0] exp2;
    reg        write_eff;

    register_file dut (
        .clk(clk),
        .rs1_addr(rs1_addr),
        .rs2_addr(rs2_addr),
        .rs1_data(rs1_data),
        .rs2_data(rs2_data),
        .rd_addr(rd_addr),
        .rd_data(rd_data),
        .reg_write(reg_write),
        .valid(valid)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    function [31:0] pat;
        input [4:0] idx;
        begin
            pat = 32'hC0DE0000 + idx * 32'd257;
        end
    endfunction

    task check_ports;
        input [31:0] want1;
        input [31:0] want2;
        begin
            checks = checks + 1;
            if (rs1_data !== want1) begin
                failures = failures + 1;
                $display("FAIL t=%0t rs1_addr=%0d expected=%h got=%h", $time, rs1_addr, want1, rs1_data);
            end
            checks = checks + 1;
            if (rs2_data !== want2) begin
                failures = failures + 1;
                $display("FAIL t=%0t rs2_addr=%0d expected=%h got=%h", $time, rs2_addr, want2, rs2_data);
            end
        end
    endtask

    task read_check;
        input [4:0]  a1;
        input [4:0]  a2;
        input [31:0] want1;
        input [31:0] want2;
        begin
            @(negedge clk);
            reg_write = 1'b0;
            valid     = 1'b0;
            rs1_addr  = a1;
            rs2_addr  = a2;
            #1;
            check_ports(want1, want2);
        end
    endtask

    task write_reg;
        input [4:0]  addr;
        input [31:0] data;
        begin
            @(negedge clk);
            rd_addr   = addr;
            rd_data   = data;
            reg_write = 1'b1;
            valid     = 1'b1;
            @(posedge clk);
            #1;
            reg_write = 1'b0;
            valid     = 1'b0;
            if (addr != 5'd0)
                model[addr] = data;
        end
    endtask

    task write_case;
        input [4:0]  a1;
        input [4:0]  a2;
        input [4:0]  wr_a;
        input [31:0] wr_d;
        input        we;
        input        vld;
        input [31:0] before1;
        input [31:0] before2;
        input [31:0] after1;
        input [31:0] after2;
        begin
            @(negedge clk);
            rs1_addr  = a1;
            rs2_addr  = a2;
            rd_addr   = wr_a;
            rd_data   = wr_d;
            reg_write = we;
            valid     = vld;
            #1;
            check_ports(before1, before2);
            @(posedge clk);
            #1;
            reg_write = 1'b0;
            valid     = 1'b0;
            #1;
            check_ports(after1, after2);
        end
    endtask

    initial begin
        $dumpfile("sim/tb_register_file.vcd");
        $dumpvars(0, tb_register_file);
    end

    initial begin
        #5000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks    = 0;
        failures  = 0;
        seed      = 32'hABCD;
        rs1_addr  = 5'd0;
        rs2_addr  = 5'd0;
        rd_addr   = 5'd0;
        rd_data   = 32'd0;
        reg_write = 1'b0;
        valid     = 1'b0;

        read_check(5'd0, 5'd0, 32'h00000000, 32'h00000000);

`ifdef SIM_ZERO_REGS
        for (i = 0; i < 32; i = i + 1)
            read_check(i[4:0], 5'd31 - i[4:0], 32'h00000000, 32'h00000000);
`endif

        for (i = 1; i < 32; i = i + 1)
            write_reg(i[4:0], pat(i[4:0]));

        read_check(5'd1, 5'd31, 32'hC0DE0101, 32'hC0DE1F1F);
        for (i = 0; i < 32; i = i + 1)
            read_check(i[4:0], 5'd31 - i[4:0],
                       (i == 0) ? 32'd0 : pat(i[4:0]),
                       (i == 31) ? 32'd0 : pat(5'd31 - i[4:0]));

        write_case(5'd0, 5'd0, 5'd0, 32'hFFFFFFFF, 1'b1, 1'b1,
                   32'h00000000, 32'h00000000, 32'h00000000, 32'h00000000);

        write_case(5'd5, 5'd5, 5'd5, 32'hDEADBEEF, 1'b1, 1'b1,
                   32'hDEADBEEF, 32'hDEADBEEF, 32'hDEADBEEF, 32'hDEADBEEF);

        write_case(5'd6, 5'd7, 5'd6, 32'h12345678, 1'b1, 1'b1,
                   32'h12345678, pat(5'd7), 32'h12345678, pat(5'd7));

        write_case(5'd8, 5'd9, 5'd9, 32'h0BADF00D, 1'b1, 1'b1,
                   pat(5'd8), 32'h0BADF00D, pat(5'd8), 32'h0BADF00D);

        write_case(5'd5, 5'd5, 5'd5, 32'h11111111, 1'b0, 1'b1,
                   32'hDEADBEEF, 32'hDEADBEEF, 32'hDEADBEEF, 32'hDEADBEEF);

        write_case(5'd5, 5'd5, 5'd5, 32'h22222222, 1'b1, 1'b0,
                   32'hDEADBEEF, 32'hDEADBEEF, 32'hDEADBEEF, 32'hDEADBEEF);

        write_case(5'd11, 5'd12, 5'd10, 32'h33333333, 1'b1, 1'b1,
                   pat(5'd11), pat(5'd12), pat(5'd11), pat(5'd12));
        read_check(5'd10, 5'd10, 32'h33333333, 32'h33333333);

        write_reg(5'd20, 32'hAAAAAAAA);
        write_reg(5'd20, 32'h55555555);
        read_check(5'd20, 5'd0, 32'h55555555, 32'h00000000);

        for (i = 1; i < 32; i = i + 1)
            write_reg(i[4:0], pat(i[4:0]) ^ 32'hFFFFFFFF);

        for (i = 0; i < 3000; i = i + 1) begin
            r_a = $random(seed);
            r_b = $random(seed);
            r_c = $random(seed);
            r_d = $random(seed);
            @(negedge clk);
            rs1_addr  = r_a[5] ? {2'b00, r_a[2:0]} : r_a[4:0];
            rs2_addr  = r_b[5] ? {2'b00, r_b[2:0]} : r_b[4:0];
            rd_addr   = r_c[5] ? {2'b00, r_c[2:0]} : r_c[4:0];
            rd_data   = r_d;
            reg_write = r_c[8] | r_c[9];
            valid     = r_c[10] | r_c[11];
            #1;
            write_eff = reg_write & valid & (rd_addr != 5'd0);
            exp1 = (rs1_addr == 5'd0) ? 32'd0 :
                   (write_eff && rd_addr == rs1_addr) ? rd_data : model[rs1_addr];
            exp2 = (rs2_addr == 5'd0) ? 32'd0 :
                   (write_eff && rd_addr == rs2_addr) ? rd_data : model[rs2_addr];
            check_ports(exp1, exp2);
            @(posedge clk);
            if (write_eff)
                model[rd_addr] = rd_data;
        end

        reg_write = 1'b0;
        valid     = 1'b0;

        $display("[tb_register_file] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
