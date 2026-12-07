`timescale 1ns/1ps
`include "defs.vh"

module tb_csr;

    reg  [31:0] instr;
    reg         instr_valid;
    wire        csr_valid;
    wire        csr_uses_rs1;

    csr_decoder u_dec (
        .instr(instr), .instr_valid(instr_valid),
        .csr_valid(csr_valid), .csr_uses_rs1(csr_uses_rs1)
    );

    reg         clk;
    reg         rst_n;
    reg         access;
    reg         write_block;
    reg  [11:0] addr;
    reg  [2:0]  funct3;
    reg  [4:0]  src_field;
    reg  [31:0] rs1_value;
    wire [31:0] rdata;
    wire [4:0]  counter_index;
    reg  [63:0] counter_value;
    reg  [2:0]  fault_status;
    reg  [31:0] fault_pc;
    reg         halted;
    wire [18:0] count_inhibit;
    wire        monitor_clear;
    wire        bp_enable;
    wire        iso_enable;
    wire        bubble_gate_enable;
    wire [3:0]  fault_ctrl;
    wire [2:0]  fault_status_clear;

    csr_file #(.BPRED(1), .BP_INDEX_BITS(5), .BP_HIST_BITS(2), .IMEM_PARITY(1)) dut (
        .clk(clk), .rst_n(rst_n), .access(access), .write_block(write_block), .addr(addr),
        .funct3(funct3), .src_field(src_field), .rs1_value(rs1_value), .rdata(rdata),
        .counter_index(counter_index), .counter_value(counter_value),
        .fault_status(fault_status), .fault_pc(fault_pc), .halted(halted),
        .count_inhibit(count_inhibit), .monitor_clear(monitor_clear), .bp_enable(bp_enable),
        .iso_enable(iso_enable), .bubble_gate_enable(bubble_gate_enable),
        .fault_ctrl(fault_ctrl), .fault_status_clear(fault_status_clear)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "check.vh"

    integer a;
    integer f;
    integer s;
    reg known;
    reg writable;
    reg writes;
    reg want;

    task access_csr;
        input [11:0] a_in;
        input [2:0]  f_in;
        input [4:0]  field;
        input [31:0] value;
        begin
            @(negedge clk);
            access = 1'b1;
            addr = a_in;
            funct3 = f_in;
            src_field = field;
            rs1_value = value;
            @(negedge clk);
            access = 1'b0;
            src_field = 5'd0;
            funct3 = 3'b010;
            #1;
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        access = 0;
        write_block = 0;
        addr = 0;
        funct3 = 3'b010;
        src_field = 0;
        rs1_value = 0;
        counter_value = 64'h1234_5678_9ABC_DEF0;
        fault_status = 3'b101;
        fault_pc = 32'h0000_0044;
        halted = 0;
        instr = 0;
        instr_valid = 1;
        rst_n = 1'b0;
        repeat (2) @(negedge clk);
        rst_n = 1'b1;

        for (a = 0; a < 4096; a = a + 1) begin
            writable = (a == 'h320 || a == 'h7C0 || a == 'h7C1 || a == 'h7C2);
            known = writable || a == 'h7C3 || a == 'hFC0 || a == 'hFC1 ||
                    a == 'hC00 || a == 'hC02 || a == 'hC80 || a == 'hC82 ||
                    (a >= 'hB00 && a <= 'hB12 && a != 'hB01) ||
                    (a >= 'hB80 && a <= 'hB92 && a != 'hB81);
            for (f = 0; f < 8; f = f + 1) begin
                for (s = 0; s < 2; s = s + 1) begin
                    instr = {a[11:0], (s == 0) ? 5'd0 : 5'd3, f[2:0], 5'd1, 7'b1110011};
                    #1;
                    writes = (f[1:0] == 2'b01) || (s == 1);
                    want = (f[1:0] != 2'b00) && known && (writable || !writes);
                    check(csr_valid == want, "decoder legality");
                    check(csr_uses_rs1 == (want && !f[2]), "decoder rs1 use");
                end
            end
        end
        instr = {12'hB00, 5'd0, 3'b010, 5'd1, 7'b1110011};
        instr_valid = 0;
        #1;
        check(!csr_valid, "bubble is not a CSR access");

        check(bp_enable && iso_enable && bubble_gate_enable, "hwctl reset");
        check_eq("faultctl reset", fault_ctrl, 4'b0011);
        check_eq("inhibit reset", count_inhibit, 0);

        addr = 12'hB00; #1; check_eq("low half", rdata, 32'h9ABC_DEF0);
        addr = 12'hB80; #1; check_eq("high half", rdata, 32'h1234_5678);
        addr = 12'hC02; #1; check_eq("instret index", counter_index, 2);
        addr = 12'hB12; #1; check_eq("last index", counter_index, 18);
        addr = 12'h7C2; #1; check_eq("fault status", rdata, 5);
        addr = 12'h7C3; #1; check_eq("fault pc", rdata, 32'h44);
        addr = 12'hFC0; #1; check_eq("power status", rdata, 4'b0111);
        addr = 12'hFC1; #1; check_eq("predictor info", rdata, 32'h0001_0205);

        access_csr(12'h320, 3'b001, 5'd1, 32'hFFFF_FFFF);
        check_eq("inhibit write masks bit 1", count_inhibit, 19'h7FFFD);
        access_csr(12'h320, 3'b011, 5'd1, 32'h0000_0005);
        check_eq("inhibit clear bits", count_inhibit, 19'h7FFF8);
        access_csr(12'h320, 3'b010, 5'd1, 32'h0000_0001);
        check_eq("inhibit set bits", count_inhibit, 19'h7FFF9);
        access_csr(12'h320, 3'b001, 5'd0, 32'd0);
        check_eq("csrrw x0 writes zero", count_inhibit, 0);
        access_csr(12'h320, 3'b101, 5'd9, 32'hFFFF_FFFF);
        check_eq("immediate form", count_inhibit, 9);
        access_csr(12'h320, 3'b010, 5'd0, 32'hFFFF_FFFF);
        check_eq("csrrs x0 does not write", count_inhibit, 9);

        access_csr(12'h7C0, 3'b111, 5'd7, 32'd0);
        check(!bp_enable && !iso_enable && !bubble_gate_enable, "hwctl cleared");
        access_csr(12'h7C0, 3'b110, 5'd5, 32'd0);
        check(bp_enable && !iso_enable && bubble_gate_enable, "hwctl set");
        access_csr(12'h7C1, 3'b101, 5'd8, 32'd0);
        check_eq("fault control", fault_ctrl, 8);

        write_block = 1;
        access_csr(12'h7C1, 3'b101, 5'd7, 32'd0);
        check_eq("blocked write", fault_ctrl, 8);
        write_block = 0;

        @(negedge clk);
        access = 1; addr = 12'h7C0; funct3 = 3'b110; src_field = 5'd8; #1;
        check(monitor_clear, "clear strobe");
        funct3 = 3'b001; addr = 12'h7C2; src_field = 5'd1; rs1_value = 32'h6; #1;
        check_eq("write-one-to-clear", fault_status_clear, 3'b110);
        check(!monitor_clear, "no clear strobe");
        funct3 = 3'b010; #1;
        check_eq("csrrs cannot clear status", fault_status_clear, 0);
        access = 0;

        $display("[tb_csr] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
