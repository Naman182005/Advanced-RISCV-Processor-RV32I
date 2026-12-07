`timescale 1ns/1ps

module tb_clock_gate;

    reg  clk;
    reg  enable;
    reg  test_enable;
    wire gclk;

    clock_gate dut (.clk(clk), .enable(enable), .test_enable(test_enable), .gclk(gclk));

    integer checks;
    integer failures;
    integer seed;
    integer i;
    integer gclk_edges;
    integer expected_edges;
    reg [31:0] rnd;
    reg        armed;
    time       rise_time;
    time       fall_time;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        $dumpfile("sim/tb_clock_gate.vcd");
        $dumpvars(0, tb_clock_gate);
    end

    always @(posedge gclk) begin
        gclk_edges = gclk_edges + 1;
        checks = checks + 1;
        if (!clk) begin
            failures = failures + 1;
            $display("FAIL gclk rose while clk low at %0t", $time);
        end
        rise_time = $time;
        armed = 1'b1;
    end

    always @(negedge gclk) begin
        if (clk) begin
            failures = failures + 1;
            $display("FAIL gclk fell while clk high at %0t", $time);
        end
        fall_time = $time;
        if (armed) begin
            checks = checks + 1;
            if (fall_time - rise_time != 5) begin
                failures = failures + 1;
                $display("FAIL gclk pulse width %0t expected 5", fall_time - rise_time);
            end
            armed = 1'b0;
        end
    end

    always @(gclk) begin
        checks = checks + 1;
        if (gclk && !clk) begin
            failures = failures + 1;
            $display("FAIL gclk high while clk low at %0t", $time);
        end
    end

    task expect_pulse;
        input want;
        input [8*24-1:0] label;
        integer edges_before;
        begin
            edges_before = gclk_edges;
            @(posedge clk);
            #1;
            checks = checks + 1;
            if ((gclk_edges - edges_before) != want) begin
                failures = failures + 1;
                $display("FAIL %0s expected_pulse=%0d got=%0d", label, want, gclk_edges - edges_before);
            end
            expected_edges = expected_edges + want;
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;
        seed = 32'h6A7E;
        gclk_edges = 0;
        expected_edges = 0;
        rise_time = 0;
        fall_time = 0;
        armed = 1'b0;
        enable = 1'b0;
        test_enable = 1'b0;

        @(negedge clk);
        enable = 1'b0;
        expect_pulse(0, "disabled");
        @(negedge clk);
        enable = 1'b1;
        expect_pulse(1, "enabled at low phase");
        @(negedge clk);
        expect_pulse(1, "stays enabled");
        @(negedge clk);
        enable = 1'b0;
        expect_pulse(0, "disabled again");

        @(negedge clk);
        enable = 1'b0;
        test_enable = 1'b1;
        expect_pulse(1, "test enable forces on");
        @(negedge clk);
        test_enable = 1'b0;
        expect_pulse(0, "test enable released");

        @(negedge clk);
        enable = 1'b1;
        @(posedge clk);
        #1;
        enable = 1'b0;
        #2;
        checks = checks + 1;
        if (gclk !== 1'b1) begin
            failures = failures + 1;
            $display("FAIL enable dropping while clk high must not truncate gclk");
        end
        expected_edges = expected_edges + 1;

        @(negedge clk);
        enable = 1'b0;
        #1;
        @(posedge clk);
        #1;
        enable = 1'b1;
        #2;
        checks = checks + 1;
        if (gclk !== 1'b0) begin
            failures = failures + 1;
            $display("FAIL enable rising while clk high must not create gclk pulse");
        end
        @(negedge clk);
        enable = 1'b1;
        expect_pulse(1, "enable seen next cycle");

        for (i = 0; i < 2000; i = i + 1) begin
            rnd = $random(seed);
            @(negedge clk);
            enable = rnd[0];
            test_enable = rnd[1] & rnd[2];
            expect_pulse(rnd[0] | (rnd[1] & rnd[2]), "random");
        end

        @(negedge clk);
        checks = checks + 1;
        if (gclk_edges != expected_edges) begin
            failures = failures + 1;
            $display("FAIL total gclk edges expected=%0d got=%0d", expected_edges, gclk_edges);
        end

        $display("[tb_clock_gate] checks=%0d failures=%0d gclk_edges=%0d", checks, failures, gclk_edges);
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
