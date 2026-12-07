integer checks;
integer failures;

task check;
    input             ok;
    input [8*40-1:0]  what;
    begin
        checks = checks + 1;
        if (ok !== 1'b1) begin
            failures = failures + 1;
            if (failures <= 30)
                $display("FAIL %0s at time %0t", what, $time);
        end
    end
endtask

task check_eq;
    input [8*40-1:0] what;
    input [63:0]     got;
    input [63:0]     want;
    begin
        checks = checks + 1;
        if (got !== want) begin
            failures = failures + 1;
            if (failures <= 30)
                $display("FAIL %0s expected=%0d got=%0d at time %0t", what, want, got, $time);
        end
    end
endtask
