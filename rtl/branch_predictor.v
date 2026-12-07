`timescale 1ns/1ps

module branch_predictor #(
    parameter INDEX_BITS = 4,
    parameter HIST_BITS  = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire [31:0] if_pc,
    input  wire        stall,
    input  wire        flush,
    input  wire        ex_valid,
    input  wire        ex_branch,
    input  wire        ex_jump,
    input  wire        ex_taken,
    input  wire [31:0] ex_target,
    input  wire [31:0] ex_pc,
    output wire        if_pred_taken,
    output wire [31:0] if_pred_target,
    output wire        ex_mispredict,
    output wire [31:0] ex_correct_pc
);

    localparam ENTRIES = 1 << INDEX_BITS;
    localparam [31:0] HIST_MASK = (32'd1 << HIST_BITS) - 32'd1;

    reg [ENTRIES-1:0]    btb_valid;
    reg [ENTRIES-1:0]    btb_is_jump;
    reg [31:INDEX_BITS+2] btb_tag [0:ENTRIES-1];
    reg [31:0]           btb_target [0:ENTRIES-1];

    reg [ENTRIES-1:0]    ctr_hi;
    reg [ENTRIES-1:0]    ctr_lo;
    reg [INDEX_BITS-1:0] history;

    wire [INDEX_BITS-1:0] if_index = if_pc[INDEX_BITS+1:2];
    wire [INDEX_BITS-1:0] if_dir_index = if_index ^ (history & HIST_MASK[INDEX_BITS-1:0]);
    wire if_hit = btb_valid[if_index] & (btb_tag[if_index] == if_pc[31:INDEX_BITS+2]);
    wire [1:0] if_counter = {ctr_hi[if_dir_index], ctr_lo[if_dir_index]};

    assign if_pred_taken  = enable & if_hit & (btb_is_jump[if_index] | if_counter[1]);
    assign if_pred_target = if_hit ? btb_target[if_index] : 32'd0;

    reg                  id_pred_taken;
    reg [31:0]           id_pred_target;
    reg [INDEX_BITS-1:0] id_dir_index;
    reg                  ex_pred_taken;
    reg [31:0]           ex_pred_target;
    reg [INDEX_BITS-1:0] ex_dir_index;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_pred_taken <= 1'b0;
            ex_pred_taken <= 1'b0;
        end else begin
            if (flush)
                id_pred_taken <= 1'b0;
            else if (!stall)
                id_pred_taken <= if_pred_taken;

            if (flush || stall)
                ex_pred_taken <= 1'b0;
            else
                ex_pred_taken <= id_pred_taken;
        end
    end

    always @(posedge clk) begin
        if (!stall) begin
            id_pred_target <= if_pred_target;
            id_dir_index   <= if_dir_index;
        end
        ex_pred_target <= id_pred_target;
        ex_dir_index   <= id_dir_index;
    end

    assign ex_mispredict = ex_valid &
                           ((ex_taken != ex_pred_taken) |
                            (ex_taken & (ex_target != ex_pred_target)));
    assign ex_correct_pc = ex_taken ? ex_target : (ex_pc + 32'd4);

    wire [INDEX_BITS-1:0] ex_index = ex_pc[INDEX_BITS+1:2];
    wire train = enable & ex_valid & (ex_branch | ex_jump);
    wire [1:0] old_counter = {ctr_hi[ex_dir_index], ctr_lo[ex_dir_index]};
    wire [1:0] new_counter = ex_taken ? ((old_counter == 2'b11) ? 2'b11 : old_counter + 2'b01)
                                      : ((old_counter == 2'b00) ? 2'b00 : old_counter - 2'b01);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btb_valid <= {ENTRIES{1'b0}};
            history   <= {INDEX_BITS{1'b0}};
            ctr_hi    <= {ENTRIES{1'b0}};
            ctr_lo    <= {ENTRIES{1'b1}};
        end else if (train) begin
            if (ex_branch) begin
                ctr_hi[ex_dir_index] <= new_counter[1];
                ctr_lo[ex_dir_index] <= new_counter[0];
                history <= (history << 1) | ex_taken;
            end
            if (ex_taken)
                btb_valid[ex_index] <= 1'b1;
        end
    end

    always @(posedge clk) begin
        if (train && ex_taken) begin
            btb_tag[ex_index]     <= ex_pc[31:INDEX_BITS+2];
            btb_target[ex_index]  <= ex_target;
            btb_is_jump[ex_index] <= ex_jump;
        end
    end

endmodule
