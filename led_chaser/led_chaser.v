`timescale 1ns / 1ps
module led_chaser #(
    parameter integer CLK_FREQ  = 100_000_000,  // board clock in Hz
    parameter integer STEP_FREQ = 4             // pattern steps per second)
 (  input  wire       clk,
    input  wire       rst,   // active-high reset
    input  wire [1:0] sw,    // pattern select
    output wire [7:0] led);

    // 1. Clock divider
    localparam integer DIV_MAX   = CLK_FREQ / STEP_FREQ - 1;
    localparam integer DIV_WIDTH = (DIV_MAX > 0) ? $clog2(DIV_MAX + 1) : 1;

    reg [DIV_WIDTH-1:0] div_cnt = 0;
    reg                 tick    = 1'b0;

    // 2. FSM states
    localparam [1:0] S_LEFT_RIGHT = 2'b00,
                     S_RIGHT_LEFT = 2'b01,
                     S_ALTERNATE  = 2'b10,
                     S_ALL_BLINK  = 2'b11;

    reg [1:0] state = S_LEFT_RIGHT;
    reg [1:0] next_state;

    // 3. Shift register
    reg [7:0] shreg = 8'b1000_0000;

    // FIX: two flip-flop synchronizers for the asynchronous inputs
    reg [1:0] rst_ff  = 2'b00;
    reg [1:0] sw_meta = 2'b00;
    reg [1:0] sw_sync = 2'b00;

    always @(posedge clk) begin
        rst_ff  <= {rst_ff[0], rst};
        sw_meta <= sw;
        sw_sync <= sw_meta;
    end

    wire rst_sync = rst_ff[1];

    // Clock divider: 1-cycle tick at STEP_FREQ
    always @(posedge clk) begin
        if (rst_sync) begin
            div_cnt <= 0;
            tick    <= 1'b0;
        end else if (div_cnt == DIV_MAX) begin
            div_cnt <= 0;
            tick    <= 1'b1;
        end else begin
            div_cnt <= div_cnt + 1'b1;
            tick    <= 1'b0;
        end
    end

    // FSM next-state logic (decoder of switches)
    always @(*) begin
        case (sw_sync)
            2'b00:   next_state = S_LEFT_RIGHT;
            2'b01:   next_state = S_RIGHT_LEFT;
            2'b10:   next_state = S_ALTERNATE;
            default: next_state = S_ALL_BLINK;
        endcase
    end

    // FSM state register + shift register
    always @(posedge clk) begin
        if (rst_sync) begin
            state <= S_LEFT_RIGHT;
            shreg <= 8'b1000_0000;
        end else if (next_state != state) begin
            state <= next_state;                       // load start pattern
            case (next_state)
                S_LEFT_RIGHT: shreg <= 8'b1000_0000;
                S_RIGHT_LEFT: shreg <= 8'b0000_0001;
                S_ALTERNATE:  shreg <= 8'b1010_1010;
                default:      shreg <= 8'b1111_1111;
            endcase
        end else if (tick) begin
            case (state)
                S_LEFT_RIGHT: shreg <= {shreg[0], shreg[7:1]};   // rotate right
                S_RIGHT_LEFT: shreg <= {shreg[6:0], shreg[7]};   // rotate left
                default:      shreg <= ~shreg;                   // alternate / all blink
            endcase
        end
    end

    assign led = shreg;
endmodule
