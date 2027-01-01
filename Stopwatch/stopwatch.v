`timescale 1ns / 1ps
module stopwatch #(
    parameter integer CLK_FREQ  = 100_000_000,  // board clock in Hz
    parameter integer TICK_FREQ = 100,          // 100 Hz = 0.01 s resolution
    parameter integer SCAN_DIV  = 25_000        // clocks per displayed digit
)(
    input  wire       clk,
    input  wire       reset,   // active-high
    input  wire       start,
    input  wire       stop,
    output reg  [6:0] seg,     // {a,b,c,d,e,f,g}, active-low
    output reg  [3:0] an       // digit enables, active-low
);

    localparam integer TICK_MAX = CLK_FREQ / TICK_FREQ - 1;

    reg [$clog2(TICK_MAX + 1)-1:0] tick_count      = 0;
    reg [$clog2(SCAN_DIV)-1:0]     scan_count      = 0;
    reg                            running         = 1'b0;
    reg [13:0]                     stopwatch_count = 0;   // 0 to 9999
    reg [1:0]                      digit_select    = 0;

    // FIX: two flip-flop synchronizers for the asynchronous button inputs
    reg [1:0] reset_ff = 2'b00;
    reg [1:0] start_ff = 2'b00;
    reg [1:0] stop_ff  = 2'b00;

    always @(posedge clk) begin
        reset_ff <= {reset_ff[0], reset};
        start_ff <= {start_ff[0], start};
        stop_ff  <= {stop_ff[0],  stop};
    end

    wire reset_s = reset_ff[1];
    wire start_s = start_ff[1];
    wire stop_s  = stop_ff[1];

    // Stopwatch counting and control
    always @(posedge clk) begin
        if (reset_s) begin
            stopwatch_count <= 0;
            tick_count      <= 0;
            running         <= 1'b0;
        end else begin
            if (start_s) running <= 1'b1;
            if (stop_s)  running <= 1'b0;   // stop has priority

            if (running) begin
                if (tick_count == TICK_MAX) begin
                    tick_count <= 0;
                    if (stopwatch_count == 9999)
                        stopwatch_count <= 0;
                    else
                        stopwatch_count <= stopwatch_count + 1'b1;
                end else begin
                    tick_count <= tick_count + 1'b1;
                end
            end
        end
    end

    // Seven-segment display scanning
    always @(posedge clk) begin
        if (reset_s) begin
            scan_count   <= 0;
            digit_select <= 0;
        end else if (scan_count == SCAN_DIV - 1) begin
            scan_count   <= 0;
            digit_select <= digit_select + 1'b1;   // 3 wraps to 0
        end else begin
            scan_count <= scan_count + 1'b1;
        end
    end

    // Split the count into four decimal digits
    wire [3:0] digit0 =  stopwatch_count          % 10;
    wire [3:0] digit1 = (stopwatch_count / 10)    % 10;
    wire [3:0] digit2 = (stopwatch_count / 100)   % 10;
    wire [3:0] digit3 = (stopwatch_count / 1000)  % 10;

    reg [3:0] current_digit;

    // Digit multiplexer
    always @(*) begin
        case (digit_select)
            2'd0:    begin current_digit = digit0; an = 4'b1110; end
            2'd1:    begin current_digit = digit1; an = 4'b1101; end
            2'd2:    begin current_digit = digit2; an = 4'b1011; end
            default: begin current_digit = digit3; an = 4'b0111; end
        endcase
    end

    // Seven-segment decoder
    always @(*) begin
        case (current_digit)
            4'd0:    seg = 7'b0000001;
            4'd1:    seg = 7'b1001111;
            4'd2:    seg = 7'b0010010;
            4'd3:    seg = 7'b0000110;
            4'd4:    seg = 7'b1001100;
            4'd5:    seg = 7'b0100100;
            4'd6:    seg = 7'b0100000;
            4'd7:    seg = 7'b0001111;
            4'd8:    seg = 7'b0000000;
            4'd9:    seg = 7'b0000100;
            default: seg = 7'b1111111;
        endcase
    end
endmodule
