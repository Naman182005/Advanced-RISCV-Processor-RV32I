set signals [list \
    tb_riscv_core.dut.clk \
    tb_riscv_core.dut.rst_sync_n \
    tb_riscv_core.dut.pc[31:0] \
    tb_riscv_core.dut.if_id_instr[31:0] \
    tb_riscv_core.dut.if_id_valid \
    tb_riscv_core.dut.id_ex_valid \
    tb_riscv_core.dut.ex_mem_valid \
    tb_riscv_core.dut.mem_wb_valid \
    tb_riscv_core.dut.load_use_stall \
    tb_riscv_core.dut.redirect_taken \
    tb_riscv_core.dut.redirect_pc[31:0] \
    tb_riscv_core.dut.fwd_a_sel[1:0] \
    tb_riscv_core.dut.fwd_b_sel[1:0] \
    tb_riscv_core.dut.alu_result[31:0] \
    tb_riscv_core.dut.custom_result[31:0] \
    tb_riscv_core.dut.ex_mem_result[31:0] \
    tb_riscv_core.dut.dmem_we \
    tb_riscv_core.dut.dmem_addr[31:0] \
    tb_riscv_core.dut.dmem_wdata[31:0] \
    tb_riscv_core.dut.wb_data[31:0] \
    tb_riscv_core.dut.retire \
    tb_riscv_core.dut.illegal_instr \
    tb_riscv_core.dut.commit_reg_write \
    tb_riscv_core.dut.commit_rd[4:0] \
    tb_riscv_core.dut.commit_wdata[31:0] \
    tb_riscv_core.dut.clk_regfile \
    tb_riscv_core.dut.clk_id_ex_data \
    tb_riscv_core.dut.perf_cycles[31:0] \
    tb_riscv_core.dut.perf_instret[31:0] \
    tb_riscv_core.dut.perf_load_use_stalls[31:0] \
    tb_riscv_core.dut.perf_redirects[31:0] \
]
gtkwave::addSignalsFromList $signals
gtkwave::/Edit/UnHighlight_All
gtkwave::/Time/Zoom/Zoom_Full
