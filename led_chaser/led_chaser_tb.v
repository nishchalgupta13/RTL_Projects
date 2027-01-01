`timescale 1ns / 1ps

module tb_led_chaser;
    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg  [1:0] sw  = 2'b00;
    wire [7:0] led;

    led_chaser #(.CLK_FREQ(8), .STEP_FREQ(1)) uut (
        .clk(clk), .rst(rst), .sw(sw), .led(led)
    );

    always #5 clk = ~clk;          // 10 ns period = 100 MHz

    initial begin
        $dumpfile("led_chaser.vcd");
        $dumpvars(0, tb_led_chaser);
        $monitor("t=%0d ns  sw=%b  led=%b", $time, sw, led);

        #20;  rst = 1'b0;
        sw = 2'b00; #800;          // left to right
        sw = 2'b01; #800;          // right to left
        sw = 2'b10; #400;          // alternate blinking
        sw = 2'b11; #400;          // all ON/OFF
        $display("Simulation complete");
        $finish;                   // FIX: stops the free-running clock
    end
endmodule
