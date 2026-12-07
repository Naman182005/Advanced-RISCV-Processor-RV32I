`timescale 1ns/1ps

module fault_unit (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        halt_enable,
    input  wire        if_imem_error,
    input  wire        stall,
    input  wire        flush,
    input  wire        id_valid,
    input  wire        id_rs1_error,
    input  wire        id_rs2_error,
    input  wire        ex_valid,
    input  wire        ex_rs1_from_regfile,
    input  wire        ex_rs2_from_regfile,
    input  wire [31:0] ex_pc,
    input  wire        mem_valid,
    input  wire        mem_dmem_error,
    input  wire [2:0]  status_clear,
    output wire        ex_fault,
    output wire        mem_carried_fault,
    output wire        mem_fault,
    output wire        halt_now,
    output reg         halted,
    output reg  [2:0]  status,
    output reg  [31:0] fault_pc
);

    reg id_imem_error;
    reg ex_imem_error;
    reg ex_rs1_error;
    reg ex_rs2_error;
    reg mem_rf_error;
    reg mem_imem_error;
    reg [31:0] mem_pc;

    wire ex_rf_error = ex_valid & ((ex_rs1_error & ex_rs1_from_regfile) |
                                   (ex_rs2_error & ex_rs2_from_regfile));
    assign ex_fault = ex_rf_error | (ex_valid & ex_imem_error);

    assign mem_carried_fault = mem_valid & (mem_rf_error | mem_imem_error);
    assign mem_fault         = mem_carried_fault | (mem_valid & mem_dmem_error);
    assign halt_now          = mem_fault & halt_enable & ~halted;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_imem_error  <= 1'b0;
            ex_imem_error  <= 1'b0;
            ex_rs1_error   <= 1'b0;
            ex_rs2_error   <= 1'b0;
            mem_rf_error   <= 1'b0;
            mem_imem_error <= 1'b0;
        end else begin
            if (flush)
                id_imem_error <= 1'b0;
            else if (!stall)
                id_imem_error <= if_imem_error;

            if (flush || stall || !id_valid) begin
                ex_imem_error <= 1'b0;
                ex_rs1_error  <= 1'b0;
                ex_rs2_error  <= 1'b0;
            end else begin
                ex_imem_error <= id_imem_error;
                ex_rs1_error  <= id_rs1_error;
                ex_rs2_error  <= id_rs2_error;
            end

            mem_rf_error   <= ex_rf_error & ~halt_now;
            mem_imem_error <= ex_valid & ex_imem_error & ~halt_now;
        end
    end

    always @(posedge clk) begin
        mem_pc <= ex_pc;
    end

    wire [2:0] new_status = {mem_valid & mem_dmem_error,
                             mem_valid & mem_imem_error,
                             mem_valid & mem_rf_error};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            status   <= 3'b000;
            fault_pc <= 32'd0;
            halted   <= 1'b0;
        end else begin

            status <= (status & ~status_clear) | new_status;
            if (mem_fault)
                fault_pc <= mem_pc;
            if (halt_now)
                halted <= 1'b1;
        end
    end

endmodule
