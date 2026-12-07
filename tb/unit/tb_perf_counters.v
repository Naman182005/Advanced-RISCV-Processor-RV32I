`timescale 1ns/1ps

module tb_perf_counters;

    reg         clk;
    reg         rst_n;
    reg         retire;
    reg         illegal_instr;
    reg         load_use_stall;
    reg         redirect_taken;
    wire [31:0] cycle_count;
    wire [31:0] instret_count;
    wire [31:0] load_use_stall_count;
    wire [31:0] redirect_count;
    wire [31:0] illegal_count;

    wire [7:0]  narrow_cycles;
    wire [7:0]  narrow_instret;
    wire [7:0]  narrow_stalls;
    wire [7:0]  narrow_redirects;
    wire [7:0]  narrow_illegal;

    perf_counters dut (
        .clk(clk), .rst_n(rst_n),
        .retire(retire), .illegal_instr(illegal_instr),
        .load_use_stall(load_use_stall), .redirect_taken(redirect_taken),
        .cycle_count(cycle_count), .instret_count(instret_count),
        .load_use_stall_count(load_use_stall_count), .redirect_count(redirect_count),
        .illegal_count(illegal_count)
    );

    perf_counters #(.WIDTH(8)) dut_narrow (
        .clk(clk), .rst_n(rst_n),
        .retire(retire), .illegal_instr(illegal_instr),
        .load_use_stall(load_use_stall), .redirect_taken(redirect_taken),
        .cycle_count(narrow_cycles), .instret_count(narrow_instret),
        .load_use_stall_count(narrow_stalls), .redirect_count(narrow_redirects),
        .illegal_count(narrow_illegal)
    );

    integer checks;
    integer failures;
    integer seed;
    integer i;
    integer m_cycles;
    integer m_instret;
    integer m_stalls;
    integer m_redirects;
    integer m_illegal;
    reg [31:0] rnd;
    integer cpi_x1000;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        $dumpfile("sim/tb_perf_counters.vcd");
        $dumpvars(0, tb_perf_counters);
    end

    task check_counters;
        input [8*16-1:0] label;
        begin
            checks = checks + 5;
            if (cycle_count !== m_cycles[31:0]) begin
                failures = failures + 1;
                $display("FAIL %0s cycles expected=%0d got=%0d", label, m_cycles, cycle_count);
            end
            if (instret_count !== m_instret[31:0]) begin
                failures = failures + 1;
                $display("FAIL %0s instret expected=%0d got=%0d", label, m_instret, instret_count);
            end
            if (load_use_stall_count !== m_stalls[31:0]) begin
                failures = failures + 1;
                $display("FAIL %0s stalls expected=%0d got=%0d", label, m_stalls, load_use_stall_count);
            end
            if (redirect_count !== m_redirects[31:0]) begin
                failures = failures + 1;
                $display("FAIL %0s redirects expected=%0d got=%0d", label, m_redirects, redirect_count);
            end
            if (illegal_count !== m_illegal[31:0]) begin
                failures = failures + 1;
                $display("FAIL %0s illegal expected=%0d got=%0d", label, m_illegal, illegal_count);
            end
        end
    endtask

    task check_narrow;
        begin
            checks = checks + 5;
            if (narrow_cycles !== m_cycles[7:0]) begin
                failures = failures + 1;
                $display("FAIL narrow cycles expected=%0d got=%0d", m_cycles[7:0], narrow_cycles);
            end
            if (narrow_instret !== m_instret[7:0]) begin
                failures = failures + 1;
                $display("FAIL narrow instret expected=%0d got=%0d", m_instret[7:0], narrow_instret);
            end
            if (narrow_stalls !== m_stalls[7:0]) begin
                failures = failures + 1;
                $display("FAIL narrow stalls expected=%0d got=%0d", m_stalls[7:0], narrow_stalls);
            end
            if (narrow_redirects !== m_redirects[7:0]) begin
                failures = failures + 1;
                $display("FAIL narrow redirects expected=%0d got=%0d", m_redirects[7:0], narrow_redirects);
            end
            if (narrow_illegal !== m_illegal[7:0]) begin
                failures = failures + 1;
                $display("FAIL narrow illegal expected=%0d got=%0d", m_illegal[7:0], narrow_illegal);
            end
        end
    endtask

    task drive_cycle;
        input r;
        input il;
        input st;
        input rd;
        begin
            retire = r;
            illegal_instr = il;
            load_use_stall = st;
            redirect_taken = rd;
            @(posedge clk);
            m_cycles = m_cycles + 1;
            if (r) m_instret = m_instret + 1;
            if (il) m_illegal = m_illegal + 1;
            if (st) m_stalls = m_stalls + 1;
            if (rd) m_redirects = m_redirects + 1;
            #1;
            check_counters("cycle");
            check_narrow;
            @(negedge clk);
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        seed = 32'h7E57;
        m_cycles = 0; m_instret = 0; m_stalls = 0; m_redirects = 0; m_illegal = 0;
        retire = 0; illegal_instr = 0; load_use_stall = 0; redirect_taken = 0;
        rst_n = 1'b1;
        #1;
        rst_n = 1'b0;
        #2;
        check_counters("reset");
        @(negedge clk);
        @(negedge clk);
        check_counters("reset held");
        rst_n = 1'b1;

        drive_cycle(0, 0, 0, 0);
        drive_cycle(1, 0, 0, 0);
        drive_cycle(1, 0, 0, 0);
        drive_cycle(0, 0, 1, 0);
        drive_cycle(1, 0, 0, 0);
        drive_cycle(0, 0, 0, 1);
        drive_cycle(0, 1, 0, 0);
        drive_cycle(1, 0, 1, 0);
        drive_cycle(1, 0, 0, 1);

        for (i = 0; i < 700; i = i + 1) begin
            rnd = $random(seed);
            drive_cycle(rnd[0], rnd[1] & rnd[2] & ~rnd[0], rnd[3] & rnd[4], rnd[5] & rnd[6]);
        end

        cpi_x1000 = (m_cycles * 1000) / m_instret;
        checks = checks + 1;
        if (cpi_x1000 < 1000) begin
            failures = failures + 1;
            $display("FAIL cpi below one with fewer retirements than cycles: %0d", cpi_x1000);
        end

        @(negedge clk);
        #1;
        rst_n = 1'b0;
        #1;
        m_cycles = 0; m_instret = 0; m_stalls = 0; m_redirects = 0; m_illegal = 0;
        check_counters("async clear");
        check_narrow;
        @(negedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        drive_cycle(1, 0, 0, 0);
        drive_cycle(1, 0, 0, 0);

        $display("[tb_perf_counters] checks=%0d failures=%0d cpi_x1000=%0d", checks, failures, cpi_x1000);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #10000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

endmodule
