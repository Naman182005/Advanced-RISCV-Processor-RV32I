`timescale 1ns/1ps

module tb_program_counter;

    reg         clk;
    reg         rst_n;
    reg         stall;
    reg         redirect_taken;
    reg  [31:0] redirect_pc;
    wire [31:0] pc_zero;
    wire [31:0] pc_base;

    integer checks;
    integer failures;
    integer i;
    integer seed;

    reg [31:0] rnd;
    reg [31:0] rand_target;
    reg [31:0] model_zero;
    reg [31:0] model_base;

    program_counter dut_zero (
        .clk(clk),
        .rst_n(rst_n),
        .stall(stall),
        .redirect_taken(redirect_taken),
        .redirect_pc(redirect_pc),
        .pc(pc_zero)
    );

    program_counter #(.RESET_VECTOR(32'h0000_0100)) dut_base (
        .clk(clk),
        .rst_n(rst_n),
        .stall(stall),
        .redirect_taken(redirect_taken),
        .redirect_pc(redirect_pc),
        .pc(pc_base)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task compare;
        input [31:0] want_zero;
        input [31:0] want_base;
        begin
            checks = checks + 1;
            if (pc_zero !== want_zero) begin
                failures = failures + 1;
                $display("FAIL t=%0t pc_zero expected=%h got=%h", $time, want_zero, pc_zero);
            end
            checks = checks + 1;
            if (pc_base !== want_base) begin
                failures = failures + 1;
                $display("FAIL t=%0t pc_base expected=%h got=%h", $time, want_base, pc_base);
            end
        end
    endtask

    task step;
        input        rstn_in;
        input        stall_in;
        input        taken_in;
        input [31:0] target_in;
        input [31:0] want_zero;
        input [31:0] want_base;
        begin
            @(negedge clk);
            rst_n          = rstn_in;
            stall          = stall_in;
            redirect_taken = taken_in;
            redirect_pc    = target_in;
            @(posedge clk);
            #1;
            compare(want_zero, want_base);
        end
    endtask

    initial begin
        $dumpfile("sim/tb_program_counter.vcd");
        $dumpvars(0, tb_program_counter);
    end

    initial begin
        #2000000;
        $display("RESULT: FAIL (timeout)");
        $finish;
    end

    initial begin
        checks         = 0;
        failures       = 0;
        seed           = 32'hC0FFEE;
        rst_n          = 1'b1;
        stall          = 1'b0;
        redirect_taken = 1'b0;
        redirect_pc    = 32'd0;
        #2;
        rst_n = 1'b0;
        #1;
        compare(32'h00000000, 32'h00000100);

        step(1'b0, 1'b0, 1'b0, 32'h00000000, 32'h00000000, 32'h00000100);
        step(1'b0, 1'b0, 1'b1, 32'h00000040, 32'h00000000, 32'h00000100);

        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000004, 32'h00000104);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000008, 32'h00000108);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h0000000C, 32'h0000010C);

        step(1'b1, 1'b1, 1'b0, 32'h00000000, 32'h0000000C, 32'h0000010C);
        step(1'b1, 1'b1, 1'b0, 32'h00000000, 32'h0000000C, 32'h0000010C);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000010, 32'h00000110);

        step(1'b1, 1'b0, 1'b1, 32'h00000040, 32'h00000040, 32'h00000040);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000044, 32'h00000044);

        step(1'b1, 1'b1, 1'b1, 32'h00000080, 32'h00000080, 32'h00000080);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000084, 32'h00000084);

        step(1'b1, 1'b0, 1'b1, 32'hFFFFFFFC, 32'hFFFFFFFC, 32'hFFFFFFFC);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000000, 32'h00000000);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000004, 32'h00000004);

        #1;
        rst_n = 1'b0;
        #1;
        compare(32'h00000000, 32'h00000100);
        step(1'b0, 1'b0, 1'b1, 32'h00000200, 32'h00000000, 32'h00000100);
        step(1'b1, 1'b0, 1'b0, 32'h00000000, 32'h00000004, 32'h00000104);

        model_zero = 32'h00000004;
        model_base = 32'h00000104;
        for (i = 0; i < 500; i = i + 1) begin
            rnd = $random(seed);
            rand_target = $random(seed);
            rand_target[1:0] = 2'b00;
            if (rnd[11:8] == 4'd0) begin
                model_zero = 32'h00000000;
                model_base = 32'h00000100;
            end else if (rnd[7:4] < 4'd4) begin
                model_zero = rand_target;
                model_base = rand_target;
            end else if (!rnd[1]) begin
                model_zero = model_zero + 32'd4;
                model_base = model_base + 32'd4;
            end
            step(rnd[11:8] != 4'd0, rnd[1], rnd[7:4] < 4'd4, rand_target, model_zero, model_base);
        end

        $display("[tb_program_counter] checks=%0d failures=%0d", checks, failures);
        if (failures == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $finish;
    end

endmodule
