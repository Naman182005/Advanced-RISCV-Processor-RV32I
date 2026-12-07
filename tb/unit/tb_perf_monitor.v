`timescale 1ns/1ps

module tb_perf_monitor;

    reg         clk;
    reg         rst_n;
    reg         clear;
    reg  [18:0] inhibit;
    reg         ev_retire;
    reg       ev_stall;
    reg       ev_data_hazard;
    reg       ev_control;
    reg       ev_branch;
    reg       ev_mispredict;
    reg       ev_load_use;
    reg       ev_flush;
    reg       ev_mem_access;
    reg       ev_fault;
    reg       ev_exception;
    reg [1:0] ev_fwd_exmem;
    reg [1:0] ev_fwd_memwb;
    reg       ev_jump;
    reg       ev_correct;
    reg       ev_ex_idle;
    reg       ev_rf_write;
    reg  [4:0]  read_index;
    wire [63:0] read_value;

    perf_monitor #(.EVENT_WIDTH(6)) dut (
        .clk(clk), .rst_n(rst_n), .clear(clear), .inhibit(inhibit), .ev_retire(ev_retire),
        .ev_stall(ev_stall),
        .ev_data_hazard(ev_data_hazard),
        .ev_control(ev_control),
        .ev_branch(ev_branch),
        .ev_mispredict(ev_mispredict),
        .ev_load_use(ev_load_use),
        .ev_flush(ev_flush),
        .ev_mem_access(ev_mem_access),
        .ev_fault(ev_fault),
        .ev_exception(ev_exception),
        .ev_fwd_exmem(ev_fwd_exmem),
        .ev_fwd_memwb(ev_fwd_memwb),
        .ev_jump(ev_jump),
        .ev_correct(ev_correct),
        .ev_ex_idle(ev_ex_idle),
        .ev_rf_write(ev_rf_write),
        .read_index(read_index), .read_value(read_value)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    `include "check.vh"

    reg [63:0] model [0:18];
    integer i;
    integer k;
    integer seed;
    reg [31:0] rnd;

    task zero_events;
        begin
            ev_retire = 0;
            ev_stall = 0;
            ev_data_hazard = 0;
            ev_control = 0;
            ev_branch = 0;
            ev_mispredict = 0;
            ev_load_use = 0;
            ev_flush = 0;
            ev_mem_access = 0;
            ev_fault = 0;
            ev_exception = 0;
            ev_fwd_exmem = 0;
            ev_fwd_memwb = 0;
            ev_jump = 0;
            ev_correct = 0;
            ev_ex_idle = 0;
            ev_rf_write = 0;
        end
    endtask

    task clear_model;
        begin
            for (k = 0; k < 19; k = k + 1)
                model[k] = 64'd0;
        end
    endtask

    task compare;
        begin
            for (k = 0; k < 19; k = k + 1) begin
                read_index = k;
                #0;
                #1;
                if (k == 0 || k == 2)
                    check_eq("64-bit counter", read_value, model[k]);
                else if (k == 1)
                    check_eq("unused index", read_value, 64'd0);
                else
                    check_eq("event counter", read_value, model[k] % 64);
            end
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        seed = 99;
        clear = 0;
        inhibit = 19'h7FFFD;
        read_index = 0;
        zero_events;
        clear_model;
        rst_n = 1'b0;
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        for (i = 0; i < 600; i = i + 1) begin

            @(negedge clk);
            rnd = $random(seed);
            ev_retire = rnd[0];
                ev_stall = rnd[3];
                ev_data_hazard = rnd[4];
                ev_control = rnd[5];
                ev_branch = rnd[6];
                ev_mispredict = rnd[7];
                ev_load_use = rnd[8];
                ev_flush = rnd[9];
                ev_mem_access = rnd[10];
                ev_fault = rnd[11];
                ev_exception = rnd[12];
                ev_fwd_exmem = rnd[15:14] % 3;
                ev_fwd_memwb = rnd[16:15] % 3;
                ev_jump = rnd[15];
                ev_correct = rnd[16];
                ev_ex_idle = rnd[17];
                ev_rf_write = rnd[18];
            rnd = $random(seed);
            inhibit = (i % 5 == 4) ? (rnd[18:0] & 19'h7FFFD) : 19'd0;
            clear = (rnd[31:24] == 8'd0) || (i == 300);
            if (clear) begin
                clear_model;
            end else begin
                if (!inhibit[0]) model[0] = model[0] + 1;
                if (!inhibit[2]) model[2] = model[2] + ev_retire;
                if (!inhibit[3]) model[3] = model[3] + ev_stall;
                if (!inhibit[4]) model[4] = model[4] + ev_data_hazard;
                if (!inhibit[5]) model[5] = model[5] + ev_control;
                if (!inhibit[6]) model[6] = model[6] + ev_branch;
                if (!inhibit[7]) model[7] = model[7] + ev_mispredict;
                if (!inhibit[8]) model[8] = model[8] + ev_load_use;
                if (!inhibit[9]) model[9] = model[9] + ev_flush;
                if (!inhibit[10]) model[10] = model[10] + ev_mem_access;
                if (!inhibit[11]) model[11] = model[11] + ev_fault;
                if (!inhibit[12]) model[12] = model[12] + ev_exception;
                if (!inhibit[13]) model[13] = model[13] + ev_fwd_exmem;
                if (!inhibit[14]) model[14] = model[14] + ev_fwd_memwb;
                if (!inhibit[15]) model[15] = model[15] + ev_jump;
                if (!inhibit[16]) model[16] = model[16] + ev_correct;
                if (!inhibit[17]) model[17] = model[17] + ev_ex_idle;
                if (!inhibit[18]) model[18] = model[18] + ev_rf_write;
            end
            @(negedge clk);
            clear = 0;
            zero_events;
            inhibit = 19'h7FFFD;
            if (i % 7 == 0)
                compare;
        end
        compare;

        @(negedge clk);
        dut.cnt_cycle = 64'h0000_0000_FFFF_FFFF;
        inhibit = 19'd0;
        @(negedge clk);
        inhibit = 19'h7FFFD;
        read_index = 0;
        #1;
        check_eq("carry into bit 32", read_value, 64'h0000_0001_0000_0000);

        rst_n = 1'b0;
        #1;
        clear_model;
        compare;

        $display("[tb_perf_monitor] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
