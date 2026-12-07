`timescale 1ns/1ps
`include "defs.vh"

module csr_decoder (
    input  wire [31:0] instr,
    input  wire        instr_valid,
    output wire        csr_valid,
    output wire        csr_uses_rs1
);

    wire [11:0] addr   = instr[31:20];
    wire [2:0]  funct3 = instr[14:12];
    wire [4:0]  src    = instr[19:15];

    wire is_csr = instr_valid & (instr[6:0] == `OPC_SYSTEM) & (funct3[1:0] != 2'b00);

    wire writes = (funct3[1:0] == 2'b01) | (src != 5'd0);

    reg known;
    reg writable;

    always @* begin
        known    = 1'b0;
        writable = 1'b0;
        case (addr)
            `CSR_MCOUNTINHIBIT, `CSR_MHWCTL, `CSR_MFAULTCTL, `CSR_MFAULTSTAT: begin
                known    = 1'b1;
                writable = 1'b1;
            end
            `CSR_MFAULTPC, `CSR_MPWRSTAT, `CSR_MBPINFO: known = 1'b1;
            12'hC00, 12'hC02, 12'hC80, 12'hC82:         known = 1'b1;
            default: begin

                if ((addr[11:8] == 4'hB) && (addr[6:5] == 2'b00) &&
                    (addr[4:0] <= 5'd18) && (addr[4:0] != 5'd1))
                    known = 1'b1;
            end
        endcase
    end

    assign csr_valid    = is_csr & known & (writable | ~writes);
    assign csr_uses_rs1 = csr_valid & ~funct3[2];

endmodule
