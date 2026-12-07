`timescale 1ns/1ps

module tb_pipeline_registers;

    reg         clk;
    reg         rst_n;

    reg         stall;
    reg         flush;
    reg  [31:0] ifpc_in;
    reg  [31:0] ifinstr_in;
    wire [31:0] if_id_pc;
    wire [31:0] if_id_instr;
    wire        if_id_valid;

    reg         clear;
    reg         idex_en;
    reg         exmem_en;
    reg         memwb_en;
    wire        clk_data;
    reg  [20:0] idex_ctl_in;
    reg  [145:0] idex_data_in;
    wire [20:0] idex_ctl_out;
    wire [145:0] idex_data_out;

    reg  [5:0]  exmem_ctl_in;
    reg  [68:0] exmem_data_in;
    wire [5:0]  exmem_ctl_out;
    wire [68:0] exmem_data_out;

    reg  [3:0]  memwb_ctl_in;
    reg  [68:0] memwb_data_in;
    wire [3:0]  memwb_ctl_out;
    wire [68:0] memwb_data_out;

    reg         m_ifv;
    reg  [31:0] m_ifpc;
    reg  [31:0] m_ifinstr;
    reg  [20:0] m_idex_ctl;
    reg  [145:0] m_idex_data;
    reg  [5:0]  m_exmem_ctl;
    reg  [68:0] m_exmem_data;
    reg  [3:0]  m_memwb_ctl;
    reg  [68:0] m_memwb_data;

    integer checks;
    integer failures;
    integer n;
    integer seed;
    reg [8*24-1:0] tname;
    reg [31:0] r0;
    reg [31:0] r1;
    reg [31:0] r2;
    reg [31:0] r3;
    reg [31:0] r4;
    reg [31:0] r5;
    reg [31:0] r6;
    reg [31:0] r7;
    reg [31:0] r8;

    clock_gate u_data_clock_gate (
        .clk(clk), .enable(idex_en), .test_enable(1'b0), .gclk(clk_data)
    );

    if_id_reg u_if_id (
        .clk(clk), .rst_n(rst_n), .stall(stall), .flush(flush),
        .if_pc(ifpc_in), .if_instr(ifinstr_in),
        .if_id_pc(if_id_pc), .if_id_instr(if_id_instr), .if_id_valid(if_id_valid)
    );

    wire [31:0] o_pc, o_rs1d, o_rs2d, o_imm;
    wire [4:0]  o_rs1, o_rs2, o_rd;
    wire [2:0]  o_f3;
    wire [3:0]  o_alu;
    wire [1:0]  o_asel, o_res;
    wire        o_bsel, o_cust, o_mr, o_mw, o_rw, o_m2r, o_br, o_jmp, o_jalr, o_u1, o_u2, o_v, o_ill;

    id_ex_reg u_id_ex (
        .clk(clk), .clk_data(clk_data), .rst_n(rst_n), .clear(clear),
        .id_pc(idex_data_in[145:114]), .id_rs1_data(idex_data_in[113:82]),
        .id_rs2_data(idex_data_in[81:50]), .id_imm(idex_data_in[49:18]),
        .id_rs1(idex_data_in[17:13]), .id_rs2(idex_data_in[12:8]),
        .id_rd(idex_data_in[7:3]), .id_funct3(idex_data_in[2:0]),
        .id_alu_op(idex_ctl_in[20:17]), .id_op_a_sel(idex_ctl_in[16:15]),
        .id_op_b_sel(idex_ctl_in[14]), .id_res_sel(idex_ctl_in[13:12]),
        .id_custom_sel(idex_ctl_in[11]), .id_mem_read(idex_ctl_in[10]),
        .id_mem_write(idex_ctl_in[9]), .id_reg_write(idex_ctl_in[8]),
        .id_mem_to_reg(idex_ctl_in[7]), .id_branch(idex_ctl_in[6]),
        .id_jump(idex_ctl_in[5]), .id_jalr(idex_ctl_in[4]),
        .id_uses_rs1(idex_ctl_in[3]), .id_uses_rs2(idex_ctl_in[2]),
        .id_valid(idex_ctl_in[1]), .id_illegal(idex_ctl_in[0]),
        .id_ex_pc(o_pc), .id_ex_rs1_data(o_rs1d), .id_ex_rs2_data(o_rs2d), .id_ex_imm(o_imm),
        .id_ex_rs1(o_rs1), .id_ex_rs2(o_rs2), .id_ex_rd(o_rd), .id_ex_funct3(o_f3),
        .id_ex_alu_op(o_alu), .id_ex_op_a_sel(o_asel), .id_ex_op_b_sel(o_bsel),
        .id_ex_res_sel(o_res), .id_ex_custom_sel(o_cust), .id_ex_mem_read(o_mr),
        .id_ex_mem_write(o_mw), .id_ex_reg_write(o_rw), .id_ex_mem_to_reg(o_m2r),
        .id_ex_branch(o_br), .id_ex_jump(o_jmp), .id_ex_jalr(o_jalr),
        .id_ex_uses_rs1(o_u1), .id_ex_uses_rs2(o_u2), .id_ex_valid(o_v), .id_ex_illegal(o_ill)
    );

    assign idex_ctl_out  = {o_alu, o_asel, o_bsel, o_res, o_cust, o_mr, o_mw, o_rw, o_m2r,
                            o_br, o_jmp, o_jalr, o_u1, o_u2, o_v, o_ill};
    assign idex_data_out = {o_pc, o_rs1d, o_rs2d, o_imm, o_rs1, o_rs2, o_rd, o_f3};

    wire [31:0] e_res, e_store;
    wire [4:0]  e_rd;
    wire        e_mr, e_mw, e_rw, e_m2r, e_v, e_ill;

    ex_mem_reg u_ex_mem (
        .clk(clk), .rst_n(rst_n), .data_en(exmem_en),
        .ex_result(exmem_data_in[68:37]), .ex_store_data(exmem_data_in[36:5]), .ex_rd(exmem_data_in[4:0]),
        .ex_mem_read(exmem_ctl_in[5]), .ex_mem_write(exmem_ctl_in[4]),
        .ex_reg_write(exmem_ctl_in[3]), .ex_mem_to_reg(exmem_ctl_in[2]),
        .ex_valid(exmem_ctl_in[1]), .ex_illegal(exmem_ctl_in[0]),
        .ex_mem_result(e_res), .ex_mem_store_data(e_store), .ex_mem_rd(e_rd),
        .ex_mem_mem_read(e_mr), .ex_mem_mem_write(e_mw), .ex_mem_reg_write(e_rw),
        .ex_mem_mem_to_reg(e_m2r), .ex_mem_valid(e_v), .ex_mem_illegal(e_ill)
    );

    assign exmem_ctl_out  = {e_mr, e_mw, e_rw, e_m2r, e_v, e_ill};
    assign exmem_data_out = {e_res, e_store, e_rd};

    wire [31:0] w_res, w_load;
    wire [4:0]  w_rd;
    wire        w_rw, w_m2r, w_v, w_ill;

    mem_wb_reg u_mem_wb (
        .clk(clk), .rst_n(rst_n), .data_en(memwb_en),
        .mem_result(memwb_data_in[68:37]), .mem_load_data(memwb_data_in[36:5]), .mem_rd(memwb_data_in[4:0]),
        .mem_reg_write(memwb_ctl_in[3]), .mem_mem_to_reg(memwb_ctl_in[2]),
        .mem_valid(memwb_ctl_in[1]), .mem_illegal(memwb_ctl_in[0]),
        .mem_wb_result(w_res), .mem_wb_load_data(w_load), .mem_wb_rd(w_rd),
        .mem_wb_reg_write(w_rw), .mem_wb_mem_to_reg(w_m2r), .mem_wb_valid(w_v), .mem_wb_illegal(w_ill)
    );

    assign memwb_ctl_out  = {w_rw, w_m2r, w_v, w_ill};
    assign memwb_data_out = {w_res, w_load, w_rd};

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task chk;
        input [8*12-1:0] gname;
        input [159:0]    got;
        input [159:0]    want;
        begin
            checks = checks + 1;
            if (got !== want) begin
                failures = failures + 1;
                if (failures <= 50)
                    $display("FAIL %0s group=%0s expected=%h got=%h | rst_n=%b stall=%b flush=%b clear=%b",
                             tname, gname, want, got, rst_n, stall, flush, clear);
            end
        end
    endtask

    task model_reset;
        begin
            m_ifv      = 1'b0;
            m_idex_ctl = 21'd0;
            m_exmem_ctl = 6'd0;
            m_memwb_ctl = 4'd0;
        end
    endtask

    task model_edge;
        begin
            if (!rst_n) begin
                model_reset;
            end else begin
                if (flush)
                    m_ifv = 1'b0;
                else if (!stall)
                    m_ifv = 1'b1;
                m_idex_ctl  = clear ? 21'd0 : idex_ctl_in;
                m_exmem_ctl = exmem_ctl_in;
                m_memwb_ctl = memwb_ctl_in;
            end
            if (!stall) begin
                m_ifpc    = ifpc_in;
                m_ifinstr = ifinstr_in;
            end
            if (idex_en)  m_idex_data  = idex_data_in;
            if (exmem_en) m_exmem_data = exmem_data_in;
            if (memwb_en) m_memwb_data = memwb_data_in;
        end
    endtask

    task compare_all;
        begin
            chk("if_id.valid", {159'd0, if_id_valid}, {159'd0, m_ifv});
            chk("if_id.pc",    {128'd0, if_id_pc},    {128'd0, m_ifpc});
            chk("if_id.instr", {128'd0, if_id_instr}, {128'd0, m_ifinstr});
            chk("id_ex.ctl",   {139'd0, idex_ctl_out},  {139'd0, m_idex_ctl});
            chk("id_ex.data",  {14'd0, idex_data_out},  {14'd0, m_idex_data});
            chk("ex_mem.ctl",  {154'd0, exmem_ctl_out}, {154'd0, m_exmem_ctl});
            chk("ex_mem.data", {91'd0, exmem_data_out}, {91'd0, m_exmem_data});
            chk("mem_wb.ctl",  {156'd0, memwb_ctl_out}, {156'd0, m_memwb_ctl});
            chk("mem_wb.data", {91'd0, memwb_data_out}, {91'd0, m_memwb_data});
        end
    endtask

    task step;
        input [8*24-1:0] name;
        begin
            tname = name;
            @(negedge clk);
            model_edge;
            @(posedge clk);
            #1;
            compare_all;
        end
    endtask

    task glitch;
        begin
            #1;
            rst_n = 1'b0;
            #1;
            tname = "async reset pulse";
            chk("if_id.valid", {159'd0, if_id_valid}, 160'd0);
            chk("id_ex.ctl",   {139'd0, idex_ctl_out},  160'd0);
            chk("ex_mem.ctl",  {154'd0, exmem_ctl_out}, 160'd0);
            chk("mem_wb.ctl",  {156'd0, memwb_ctl_out}, 160'd0);
            #1;
            rst_n = 1'b1;
            model_reset;
        end
    endtask

    task rand_inputs;
        begin
            r0 = $random(seed); r1 = $random(seed); r2 = $random(seed); r3 = $random(seed);
            r4 = $random(seed); r5 = $random(seed); r6 = $random(seed); r7 = $random(seed);
            r8 = $random(seed);
            stall        = r0[0] & r0[1];
            flush        = r0[2] & r0[3];
            clear        = r0[4] & r0[5];
            ifpc_in      = r1;
            ifinstr_in   = r2;
            idex_ctl_in  = {r3[20:0]};
            idex_data_in = {r4, r5, r6, r7, r8[17:0]};
            exmem_ctl_in = r3[26:21];
            exmem_data_in = {r1[31:0] ^ r8, r2 ^ r5, r8[4:0]};
            memwb_ctl_in = r0[11:8];
            memwb_data_in = {r6 ^ r1, r7 ^ r2, r4[4:0]};
            idex_en      = r0[16] | r0[17];
            exmem_en     = r0[18] | r0[19];
            memwb_en     = r0[20] | r0[21];
        end
    endtask

    initial begin
        $dumpfile("sim/tb_pipeline_registers.vcd");
        $dumpvars(0, tb_pipeline_registers);
    end

    initial begin
        #50000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks   = 0;
        failures = 0;
        seed     = 32'h51DE;
        tname    = "init";
        stall = 0; flush = 0; clear = 0;
        idex_en = 1; exmem_en = 1; memwb_en = 1;
        ifpc_in = 32'd0; ifinstr_in = 32'd0;
        idex_ctl_in = 21'd0; idex_data_in = 146'd0;
        exmem_ctl_in = 6'd0; exmem_data_in = 69'd0;
        memwb_ctl_in = 4'd0; memwb_data_in = 69'd0;
        rst_n = 1'b1;
        #1;
        rst_n = 1'b0;
        #1;
        model_reset;
        tname = "reset asserted";
        chk("if_id.valid", {159'd0, if_id_valid}, 160'd0);
        chk("id_ex.ctl",   {139'd0, idex_ctl_out},  160'd0);
        chk("ex_mem.ctl",  {154'd0, exmem_ctl_out}, 160'd0);
        chk("mem_wb.ctl",  {156'd0, memwb_ctl_out}, 160'd0);

        ifpc_in = 32'h00000040; ifinstr_in = 32'hAAAA5555;
        idex_ctl_in = 21'h1FFFFF; idex_data_in = {32'h11111111, 32'h22222222, 32'h33333333, 32'h44444444, 5'd1, 5'd2, 5'd3, 3'd5};
        exmem_ctl_in = 6'h3F; exmem_data_in = {32'hDEADBEEF, 32'hCAFEF00D, 5'd9};
        memwb_ctl_in = 4'hF; memwb_data_in = {32'h01234567, 32'h89ABCDEF, 5'd17};
        step("held in reset");
        step("held in reset again");
        @(negedge clk);
        rst_n = 1'b1;
        model_edge;
        @(posedge clk);
        #1;
        tname = "reset released";
        compare_all;

        stall = 0; flush = 0; clear = 0;
        step("normal advance");

        stall = 1;
        ifpc_in = 32'h00000044; ifinstr_in = 32'h12345678;
        step("if_id stall holds");
        step("if_id stall holds 2");

        stall = 0; flush = 1;
        step("if_id flush");
        stall = 1; flush = 1;
        ifpc_in = 32'h00000048; ifinstr_in = 32'h87654321;
        step("flush beats stall");
        stall = 1; flush = 0;
        step("stall after flush");
        stall = 0; flush = 0;
        step("resume after flush");

        clear = 1;
        step("id_ex clear bubble");
        clear = 1; flush = 1; stall = 1;
        step("clear+flush+stall");
        clear = 0; flush = 0; stall = 0;
        step("resume");

        idex_ctl_in = 21'd0; exmem_ctl_in = 6'd0; memwb_ctl_in = 4'd0;
        step("bubbles propagate");
        idex_ctl_in = 21'b000000000000000000010;
        exmem_ctl_in = 6'b000010;
        memwb_ctl_in = 4'b0010;
        step("valid only");
        idex_ctl_in = 21'b000000000000000000011;
        exmem_ctl_in = 6'b000011;
        memwb_ctl_in = 4'b0011;
        step("valid and illegal");

        idex_data_in = {32'hA1A1A1A1, 32'hB2B2B2B2, 32'hC3C3C3C3, 32'hD4D4D4D4, 5'd6, 5'd7, 5'd8, 3'd2};
        exmem_data_in = {32'h0F0F0F0F, 32'hF0F0F0F0, 5'd4};
        memwb_data_in = {32'h13579BDF, 32'h2468ACE0, 5'd30};
        idex_en = 0; exmem_en = 0; memwb_en = 0;
        step("data enables off");
        step("data enables off 2");
        idex_en = 1; exmem_en = 0; memwb_en = 1;
        step("id_ex and mem_wb on");
        idex_en = 0; exmem_en = 1; memwb_en = 0;
        step("only ex_mem on");
        idex_en = 1; exmem_en = 1; memwb_en = 1;
        step("all enables on");

        @(negedge clk);
        glitch;
        model_edge;
        @(posedge clk);
        #1;
        tname = "after async pulse";
        compare_all;

        for (n = 0; n < 6000; n = n + 1) begin
            @(negedge clk);
            rand_inputs;
            if (r0[15:12] == 4'd0)
                glitch;
            model_edge;
            @(posedge clk);
            #1;
            tname = "random";
            compare_all;
        end

        $display("[tb_pipeline_registers] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
