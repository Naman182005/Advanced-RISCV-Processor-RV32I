`ifndef DEFS_VH
`define DEFS_VH

`define ALU_ADD  4'b0000
`define ALU_SUB  4'b0001
`define ALU_SLL  4'b0010
`define ALU_SLT  4'b0011
`define ALU_SLTU 4'b0100
`define ALU_XOR  4'b0101
`define ALU_SRL  4'b0110
`define ALU_SRA  4'b0111
`define ALU_OR   4'b1000
`define ALU_AND  4'b1001

`define OP_A_RS1  2'b00
`define OP_A_PC   2'b01
`define OP_A_ZERO 2'b10

`define OP_B_RS2 1'b0
`define OP_B_IMM 1'b1

`define IMM_I 3'd0
`define IMM_S 3'd1
`define IMM_B 3'd2
`define IMM_U 3'd3
`define IMM_J 3'd4

`define RES_ALU    2'b00
`define RES_CUSTOM 2'b01
`define RES_LINK   2'b10
`define RES_CSR    2'b11

`define CSR_MCOUNTINHIBIT 12'h320
`define CSR_MHWCTL        12'h7C0
`define CSR_MFAULTCTL     12'h7C1
`define CSR_MFAULTSTAT    12'h7C2
`define CSR_MFAULTPC      12'h7C3
`define CSR_MPWRSTAT      12'hFC0
`define CSR_MBPINFO       12'hFC1

`define CUSTOM_SADD 1'b0
`define CUSTOM_CPOP 1'b1

`define FWD_REGFILE 2'b00
`define FWD_EXMEM   2'b01
`define FWD_MEMWB   2'b10

`define OPC_LUI      7'b0110111
`define OPC_AUIPC    7'b0010111
`define OPC_JAL      7'b1101111
`define OPC_JALR     7'b1100111
`define OPC_BRANCH   7'b1100011
`define OPC_LOAD     7'b0000011
`define OPC_STORE    7'b0100011
`define OPC_OP_IMM   7'b0010011
`define OPC_OP       7'b0110011
`define OPC_CUSTOM0  7'b0001011
`define OPC_MISC_MEM 7'b0001111
`define OPC_SYSTEM   7'b1110011

`define BR_BEQ  3'b000
`define BR_BNE  3'b001
`define BR_BLT  3'b100
`define BR_BGE  3'b101
`define BR_BLTU 3'b110
`define BR_BGEU 3'b111

`endif
