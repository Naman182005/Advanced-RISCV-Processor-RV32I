`timescale 1ns/1ps

module hazard_detection_unit (
    input  wire       id_valid,
    input  wire [4:0] id_rs1,
    input  wire [4:0] id_rs2,
    input  wire       id_uses_rs1,
    input  wire       id_uses_rs2,
    input  wire       id_ex_valid,
    input  wire       id_ex_mem_read,
    input  wire [4:0] id_ex_rd,
    input  wire       redirect_taken,
    output wire       load_use_hazard,
    output wire       load_use_stall,
    output wire       flush_if_id,
    output wire       flush_id_ex
);

    wire rs1_match = id_uses_rs1 & (id_rs1 == id_ex_rd);
    wire rs2_match = id_uses_rs2 & (id_rs2 == id_ex_rd);

    assign load_use_hazard = id_ex_valid & id_ex_mem_read & (id_ex_rd != 5'd0) &
                             id_valid & (rs1_match | rs2_match);

    assign load_use_stall = load_use_hazard & ~redirect_taken;
    assign flush_if_id    = redirect_taken;
    assign flush_id_ex    = redirect_taken;

endmodule
