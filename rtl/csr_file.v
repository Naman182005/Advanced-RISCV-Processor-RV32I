`timescale 1ns/1ps
`include "defs.vh"

module csr_file #(
    parameter BPRED         = 0,
    parameter BP_INDEX_BITS = 4,
    parameter BP_HIST_BITS  = 0,
    parameter LOW_POWER     = 1,
    parameter RF_PARITY     = 1,
    parameter IMEM_PARITY   = 0,
    parameter DMEM_PARITY   = 0,
    parameter HALT_ON_FAULT = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        access,
    input  wire        write_block,
    input  wire [11:0] addr,
    input  wire [2:0]  funct3,
    input  wire [4:0]  src_field,
    input  wire [31:0] rs1_value,
    output reg  [31:0] rdata,
    output wire [4:0]  counter_index,
    input  wire [63:0] counter_value,
    input  wire [2:0]  fault_status,
    input  wire [31:0] fault_pc,
    input  wire        halted,
    output reg  [18:0] count_inhibit,
    output wire        monitor_clear,
    output wire        bp_enable,
    output wire        iso_enable,
    output wire        bubble_gate_enable,
    output wire [3:0]  fault_ctrl,
    output wire [2:0]  fault_status_clear
);

    localparam [31:0] BPRED_BIT = (BPRED != 0) ? 32'd1 : 32'd0;
    localparam [31:0] LP_BIT    = (LOW_POWER != 0) ? 32'd1 : 32'd0;
    localparam [31:0] FAULT_RESET = ((HALT_ON_FAULT != 0) ? 32'd8 : 32'd0) |
                                    ((DMEM_PARITY != 0) ? 32'd4 : 32'd0) |
                                    ((IMEM_PARITY != 0) ? 32'd2 : 32'd0) |
                                    ((RF_PARITY != 0) ? 32'd1 : 32'd0);
    localparam [31:0] BPINFO = (BPRED_BIT << 16) | (BP_HIST_BITS << 8) | BP_INDEX_BITS;

    reg [2:0] hwctl;
    reg [3:0] faultctl;

    assign bp_enable          = hwctl[0];
    assign iso_enable         = hwctl[1];
    assign bubble_gate_enable = hwctl[2];
    assign fault_ctrl         = faultctl;

    assign counter_index = addr[4:0];

    always @* begin
        rdata = 32'd0;
        case (addr)
            `CSR_MCOUNTINHIBIT: rdata = {13'd0, count_inhibit};
            `CSR_MHWCTL:        rdata = {29'd0, hwctl};
            `CSR_MFAULTCTL:     rdata = {28'd0, faultctl};
            `CSR_MFAULTSTAT:    rdata = {29'd0, fault_status};
            `CSR_MFAULTPC:      rdata = fault_pc;
            `CSR_MPWRSTAT:      rdata = {28'd0, halted,
                                         hwctl[2] & LP_BIT[0], hwctl[1] & LP_BIT[0], LP_BIT[0]};
            `CSR_MBPINFO:       rdata = BPINFO;
            default:            rdata = addr[7] ? counter_value[63:32] : counter_value[31:0];
        endcase
    end

    wire        use_imm  = funct3[2];
    wire [31:0] source   = use_imm ? {27'd0, src_field} : rs1_value;
    wire        do_write = access & ~write_block & ((funct3[1:0] == 2'b01) | (src_field != 5'd0));

    reg [31:0] wvalue;

    always @* begin
        case (funct3[1:0])
            2'b10:   wvalue = rdata | source;
            2'b11:   wvalue = rdata & ~source;
            default: wvalue = source;
        endcase
    end

    assign monitor_clear = do_write & (addr == `CSR_MHWCTL) & wvalue[3];

    assign fault_status_clear =
        (do_write && addr == `CSR_MFAULTSTAT && funct3[1:0] != 2'b10) ? source[2:0] : 3'b000;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count_inhibit <= 19'd0;
            hwctl         <= {1'b1, 1'b1, BPRED_BIT[0]};
            faultctl      <= FAULT_RESET[3:0];
        end else if (do_write) begin
            if (addr == `CSR_MCOUNTINHIBIT)
                count_inhibit <= wvalue[18:0] & 19'h7FFFD;
            if (addr == `CSR_MHWCTL)
                hwctl <= {wvalue[2:1], wvalue[0] & BPRED_BIT[0]};
            if (addr == `CSR_MFAULTCTL)
                faultctl <= wvalue[3:0];
        end
    end

endmodule
