`timescale 1ns/1ps

module perf_counters #(
    parameter WIDTH = 32
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             retire,
    input  wire             illegal_instr,
    input  wire             load_use_stall,
    input  wire             redirect_taken,
    output reg  [WIDTH-1:0] cycle_count,
    output reg  [WIDTH-1:0] instret_count,
    output reg  [WIDTH-1:0] load_use_stall_count,
    output reg  [WIDTH-1:0] redirect_count,
    output reg  [WIDTH-1:0] illegal_count
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_count          <= {WIDTH{1'b0}};
            instret_count        <= {WIDTH{1'b0}};
            load_use_stall_count <= {WIDTH{1'b0}};
            redirect_count       <= {WIDTH{1'b0}};
            illegal_count        <= {WIDTH{1'b0}};
        end else begin
            cycle_count <= cycle_count + 1'b1;
            if (retire)
                instret_count <= instret_count + 1'b1;
            if (load_use_stall)
                load_use_stall_count <= load_use_stall_count + 1'b1;
            if (redirect_taken)
                redirect_count <= redirect_count + 1'b1;
            if (illegal_instr)
                illegal_count <= illegal_count + 1'b1;
        end
    end

endmodule
