`timescale 1ns/1ps

module perf_monitor #(
    parameter EVENT_WIDTH = 32
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clear,
    input  wire [18:0] inhibit,
    input  wire        ev_retire,
    input  wire       ev_stall,
    input  wire       ev_data_hazard,
    input  wire       ev_control,
    input  wire       ev_branch,
    input  wire       ev_mispredict,
    input  wire       ev_load_use,
    input  wire       ev_flush,
    input  wire       ev_mem_access,
    input  wire       ev_fault,
    input  wire       ev_exception,
    input  wire [1:0] ev_fwd_exmem,
    input  wire [1:0] ev_fwd_memwb,
    input  wire       ev_jump,
    input  wire       ev_correct,
    input  wire       ev_ex_idle,
    input  wire       ev_rf_write,
    input  wire [4:0]  read_index,
    output reg  [63:0] read_value
);

    reg [63:0] cnt_cycle;
    reg [63:0] cnt_instret;
    reg [EVENT_WIDTH-1:0] cnt_stall;
    reg [EVENT_WIDTH-1:0] cnt_data_hazard;
    reg [EVENT_WIDTH-1:0] cnt_control;
    reg [EVENT_WIDTH-1:0] cnt_branch;
    reg [EVENT_WIDTH-1:0] cnt_mispredict;
    reg [EVENT_WIDTH-1:0] cnt_load_use;
    reg [EVENT_WIDTH-1:0] cnt_flush;
    reg [EVENT_WIDTH-1:0] cnt_mem_access;
    reg [EVENT_WIDTH-1:0] cnt_fault;
    reg [EVENT_WIDTH-1:0] cnt_exception;
    reg [EVENT_WIDTH-1:0] cnt_fwd_exmem;
    reg [EVENT_WIDTH-1:0] cnt_fwd_memwb;
    reg [EVENT_WIDTH-1:0] cnt_jump;
    reg [EVENT_WIDTH-1:0] cnt_correct;
    reg [EVENT_WIDTH-1:0] cnt_ex_idle;
    reg [EVENT_WIDTH-1:0] cnt_rf_write;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_cycle   <= 64'd0;
            cnt_instret <= 64'd0;
            cnt_stall <= {EVENT_WIDTH{1'b0}};
            cnt_data_hazard <= {EVENT_WIDTH{1'b0}};
            cnt_control <= {EVENT_WIDTH{1'b0}};
            cnt_branch <= {EVENT_WIDTH{1'b0}};
            cnt_mispredict <= {EVENT_WIDTH{1'b0}};
            cnt_load_use <= {EVENT_WIDTH{1'b0}};
            cnt_flush <= {EVENT_WIDTH{1'b0}};
            cnt_mem_access <= {EVENT_WIDTH{1'b0}};
            cnt_fault <= {EVENT_WIDTH{1'b0}};
            cnt_exception <= {EVENT_WIDTH{1'b0}};
            cnt_fwd_exmem <= {EVENT_WIDTH{1'b0}};
            cnt_fwd_memwb <= {EVENT_WIDTH{1'b0}};
            cnt_jump <= {EVENT_WIDTH{1'b0}};
            cnt_correct <= {EVENT_WIDTH{1'b0}};
            cnt_ex_idle <= {EVENT_WIDTH{1'b0}};
            cnt_rf_write <= {EVENT_WIDTH{1'b0}};
        end else if (clear) begin
            cnt_cycle   <= 64'd0;
            cnt_instret <= 64'd0;
            cnt_stall <= {EVENT_WIDTH{1'b0}};
            cnt_data_hazard <= {EVENT_WIDTH{1'b0}};
            cnt_control <= {EVENT_WIDTH{1'b0}};
            cnt_branch <= {EVENT_WIDTH{1'b0}};
            cnt_mispredict <= {EVENT_WIDTH{1'b0}};
            cnt_load_use <= {EVENT_WIDTH{1'b0}};
            cnt_flush <= {EVENT_WIDTH{1'b0}};
            cnt_mem_access <= {EVENT_WIDTH{1'b0}};
            cnt_fault <= {EVENT_WIDTH{1'b0}};
            cnt_exception <= {EVENT_WIDTH{1'b0}};
            cnt_fwd_exmem <= {EVENT_WIDTH{1'b0}};
            cnt_fwd_memwb <= {EVENT_WIDTH{1'b0}};
            cnt_jump <= {EVENT_WIDTH{1'b0}};
            cnt_correct <= {EVENT_WIDTH{1'b0}};
            cnt_ex_idle <= {EVENT_WIDTH{1'b0}};
            cnt_rf_write <= {EVENT_WIDTH{1'b0}};
        end else begin
            if (!inhibit[0])
                cnt_cycle <= cnt_cycle + 64'd1;
            if (ev_retire && !inhibit[2])
                cnt_instret <= cnt_instret + 64'd1;
            if (ev_stall && !inhibit[3])
                cnt_stall <= cnt_stall + 1'b1;
            if (ev_data_hazard && !inhibit[4])
                cnt_data_hazard <= cnt_data_hazard + 1'b1;
            if (ev_control && !inhibit[5])
                cnt_control <= cnt_control + 1'b1;
            if (ev_branch && !inhibit[6])
                cnt_branch <= cnt_branch + 1'b1;
            if (ev_mispredict && !inhibit[7])
                cnt_mispredict <= cnt_mispredict + 1'b1;
            if (ev_load_use && !inhibit[8])
                cnt_load_use <= cnt_load_use + 1'b1;
            if (ev_flush && !inhibit[9])
                cnt_flush <= cnt_flush + 1'b1;
            if (ev_mem_access && !inhibit[10])
                cnt_mem_access <= cnt_mem_access + 1'b1;
            if (ev_fault && !inhibit[11])
                cnt_fault <= cnt_fault + 1'b1;
            if (ev_exception && !inhibit[12])
                cnt_exception <= cnt_exception + 1'b1;
            if (!inhibit[13])
                cnt_fwd_exmem <= cnt_fwd_exmem + ev_fwd_exmem;
            if (!inhibit[14])
                cnt_fwd_memwb <= cnt_fwd_memwb + ev_fwd_memwb;
            if (ev_jump && !inhibit[15])
                cnt_jump <= cnt_jump + 1'b1;
            if (ev_correct && !inhibit[16])
                cnt_correct <= cnt_correct + 1'b1;
            if (ev_ex_idle && !inhibit[17])
                cnt_ex_idle <= cnt_ex_idle + 1'b1;
            if (ev_rf_write && !inhibit[18])
                cnt_rf_write <= cnt_rf_write + 1'b1;
        end
    end

    reg [EVENT_WIDTH-1:0] selected;

    always @* begin
        case (read_index)
            5'd3:  selected = cnt_stall;
            5'd4:  selected = cnt_data_hazard;
            5'd5:  selected = cnt_control;
            5'd6:  selected = cnt_branch;
            5'd7:  selected = cnt_mispredict;
            5'd8:  selected = cnt_load_use;
            5'd9:  selected = cnt_flush;
            5'd10:  selected = cnt_mem_access;
            5'd11:  selected = cnt_fault;
            5'd12:  selected = cnt_exception;
            5'd13:  selected = cnt_fwd_exmem;
            5'd14:  selected = cnt_fwd_memwb;
            5'd15:  selected = cnt_jump;
            5'd16:  selected = cnt_correct;
            5'd17:  selected = cnt_ex_idle;
            5'd18:  selected = cnt_rf_write;
            default: selected = {EVENT_WIDTH{1'b0}};
        endcase
    end

    always @* begin
        read_value = 64'd0;
        if (read_index == 5'd0)
            read_value = cnt_cycle;
        else if (read_index == 5'd2)
            read_value = cnt_instret;
        else
            read_value[EVENT_WIDTH-1:0] = selected;
    end

endmodule
