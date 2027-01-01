`timescale 1ns / 1ps
module stopwatch_tb;
    reg clk   = 1'b0;
    reg reset = 1'b0;
    reg start = 1'b0;
    reg stop  = 1'b0;
    wire [6:0] seg;
    wire [3:0] an;

    integer errors = 0;

    stopwatch #(
        .CLK_FREQ  (10_000),
        .TICK_FREQ (100),
        .SCAN_DIV  (25)
    ) uut (
        .clk   (clk),
        .reset (reset),
        .start (start),
        .stop  (stop),
        .seg   (seg),
        .an    (an)
    );

    always #5 clk = ~clk;

    task check(input integer expected);
        begin
            $display("t=%0d ns  count=%0d  expected=%0d",
                     $time, uut.stopwatch_count, expected);
            if (uut.stopwatch_count !== expected) errors = errors + 1;
        end
    endtask

    initial begin
        reset = 1; #100;
        reset = 0; #100;

        start = 1; #100;
        start = 0; #2_500;
        check(2);

        stop  = 1; #100;
        stop  = 0; #500; 
        check(2);

        start = 1; #100;
        start = 0; #1_500;

        reset = 1; #100;
        reset = 0; #500;  
        check(0);

        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAIL: %0d check(s) failed", errors);
        $finish;
    end
endmodule
