`timescale 1ns/1ps

module tb_fault_unit;

    reg         clk;
    reg         rst_n;
    reg         halt_enable;
    reg         if_imem_error;
    reg         stall;
    reg         flush;
    reg         id_valid;
    reg         id_rs1_error;
    reg         id_rs2_error;
    reg         ex_valid;
    reg         ex_rs1_from_regfile;
    reg         ex_rs2_from_regfile;
    reg  [31:0] ex_pc;
    reg         mem_valid;
    reg         mem_dmem_error;
    reg  [2:0]  status_clear;
    wire        ex_fault;
    wire        mem_carried_fault;
    wire        mem_fault;
    wire        halt_now;
    wire        halted;
    wire [2:0]  status;
    wire [31:0] fault_pc;

    fault_unit dut (
        .clk(clk), .rst_n(rst_n), .halt_enable(halt_enable), .if_imem_error(if_imem_error),
        .stall(stall), .flush(flush), .id_valid(id_valid), .id_rs1_error(id_rs1_error),
        .id_rs2_error(id_rs2_error), .ex_valid(ex_valid),
        .ex_rs1_from_regfile(ex_rs1_from_regfile), .ex_rs2_from_regfile(ex_rs2_from_regfile),
        .ex_pc(ex_pc), .mem_valid(mem_valid), .mem_dmem_error(mem_dmem_error),
        .status_clear(status_clear), .ex_fault(ex_fault), .mem_carried_fault(mem_carried_fault),
        .mem_fault(mem_fault), .halt_now(halt_now), .halted(halted), .status(status),
        .fault_pc(fault_pc)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "check.vh"

    task idle;
        begin
            if_imem_error = 0; stall = 0; flush = 0; id_valid = 0; id_rs1_error = 0;
            id_rs2_error = 0; ex_valid = 0; ex_rs1_from_regfile = 1; ex_rs2_from_regfile = 1;
            ex_pc = 0; mem_valid = 0; mem_dmem_error = 0; status_clear = 0;
        end
    endtask

    task reset;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            idle;
            @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    task rf_fault;
        input from_regfile;
        input [31:0] pc;
        begin
            @(negedge clk);
            idle;
            id_valid = 1;
            id_rs2_error = 1;
            @(negedge clk);
            idle;
            ex_valid = 1;
            ex_pc = pc;
            ex_rs2_from_regfile = from_regfile;
            #1;
            check(ex_fault == from_regfile, "EX qualification");
            @(negedge clk);
            idle;
            mem_valid = 1;
            #1;
            check(mem_fault == from_regfile, "fault visible in MEM");
            check(halt_now == (from_regfile && halt_enable), "halt request");
            @(negedge clk);
            idle;
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        halt_enable = 0;
        rst_n = 1'b0;
        idle;
        reset;
        check_eq("reset status", status, 0);

        rf_fault(1'b0, 32'h20);
        check_eq("forwarded operand is not a fault", status, 0);
        rf_fault(1'b1, 32'h24);
        check_eq("register file status bit", status, 3'b001);
        check_eq("fault pc", fault_pc, 32'h24);
        check(!halted, "report mode does not halt");

        @(negedge clk); idle; if_imem_error = 1;
        @(negedge clk); idle; stall = 1; id_valid = 1;
        @(negedge clk); idle; id_valid = 1;
        @(negedge clk); idle; ex_valid = 1; ex_pc = 32'h30; #1;
        check(ex_fault, "imem error reaches EX after a stall");
        @(negedge clk); idle; mem_valid = 1; #1;
        check(mem_carried_fault, "carried into MEM");
        @(negedge clk); idle;
        check_eq("imem status bit", status, 3'b011);
        check_eq("imem fault pc", fault_pc, 32'h30);

        status_clear = 3'b111;
        @(negedge clk); idle;
        check_eq("status cleared", status, 0);
        @(negedge clk); idle; if_imem_error = 1;
        @(negedge clk); idle; flush = 1; id_valid = 1;
        @(negedge clk); idle; ex_valid = 1; #1;
        check(!ex_fault, "flush discards the error");
        @(negedge clk); idle;

        @(negedge clk); idle; mem_valid = 1; mem_dmem_error = 1; status_clear = 3'b111; #1;
        check(mem_fault && !mem_carried_fault, "dmem fault in MEM");
        @(negedge clk); idle;
        check_eq("dmem status survives clear", status, 3'b100);

        reset;
        halt_enable = 1;
        rf_fault(1'b1, 32'h50);
        check(halted, "halted");
        repeat (3) @(negedge clk);
        check(halted, "halt is sticky");
        check_eq("halt fault pc", fault_pc, 32'h50);
        reset;
        check(!halted && status == 0, "reset releases halt");

        $display("[tb_fault_unit] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
