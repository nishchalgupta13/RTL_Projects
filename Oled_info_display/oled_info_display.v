`timescale 1ns / 1ps
module oled_info_display #(
    parameter integer CLK_FREQ = 100_000_000      // 100 MHz system clock
)(
    input  wire clk,
    input  wire rst,          // active-high
    input  wire sys_fault,    // 0 = OK, 1 = ERR
    output wire oled_cs,
    output wire oled_sclk,
    output wire oled_mosi,
    output wire oled_dc,      // 0 = command, 1 = data
    output reg  oled_res = 1'b0   // active-low hardware reset
);
    // FIX: synchronize the asynchronous inputs
    reg [1:0] rst_ff = 2'b00, fault_ff = 2'b00;
    always @(posedge clk) begin
        rst_ff   <= {rst_ff[0],   rst};
        fault_ff <= {fault_ff[0], sys_fault};
    end
    wire rst_s   = rst_ff[1];
    wire fault_s = fault_ff[1];

    // ---------------- 1. Counters ----------------
    localparam integer SCROLL_DIV = CLK_FREQ / 4;

    reg [$clog2(CLK_FREQ)-1:0]   sec_cnt    = 0;
    reg [$clog2(SCROLL_DIV)-1:0] scroll_cnt = 0;
    reg [3:0] bcd_ones = 0, bcd_tens = 0, bcd_hundreds = 0;
    reg [3:0] scroll_idx = 0;

    always @(posedge clk) begin
        if (rst_s) begin
            sec_cnt <= 0;  scroll_cnt <= 0;  scroll_idx <= 0;
            bcd_ones <= 0; bcd_tens <= 0;    bcd_hundreds <= 0;
        end else begin
            // 1-second BCD counter, 000 to 999
            if (sec_cnt == CLK_FREQ - 1) begin
                sec_cnt <= 0;
                if (bcd_ones == 9) begin
                    bcd_ones <= 0;
                    if (bcd_tens == 9) begin
                        bcd_tens <= 0;
                        bcd_hundreds <= (bcd_hundreds == 9) ? 4'd0 : bcd_hundreds + 4'd1;
                    end else
                        bcd_tens <= bcd_tens + 4'd1;
                end else
                    bcd_ones <= bcd_ones + 4'd1;
            end else
                sec_cnt <= sec_cnt + 1'b1;

            // Scroll one character every 250 ms
            if (scroll_cnt == SCROLL_DIV - 1) begin
                scroll_cnt <= 0;
                scroll_idx <= scroll_idx + 4'd1;   // 15 wraps to 0
            end else
                scroll_cnt <= scroll_cnt + 1'b1;
        end
    end

    // ---------------- 2. ROMs ----------------
    // SSD1306 initialization commands (25 bytes)
    function [7:0] init_cmd(input [4:0] i);
        case (i)
             0: init_cmd = 8'hAE;   1: init_cmd = 8'hD5;   2: init_cmd = 8'h80;
             3: init_cmd = 8'hA8;   4: init_cmd = 8'h3F;   5: init_cmd = 8'hD3;
             6: init_cmd = 8'h00;   7: init_cmd = 8'h40;   8: init_cmd = 8'h8D;
             9: init_cmd = 8'h14;  10: init_cmd = 8'h20;  11: init_cmd = 8'h00;
            12: init_cmd = 8'hA1;  13: init_cmd = 8'hC8;  14: init_cmd = 8'hDA;
            15: init_cmd = 8'h12;  16: init_cmd = 8'h81;  17: init_cmd = 8'hCF;
            18: init_cmd = 8'hD9;  19: init_cmd = 8'hF1;  20: init_cmd = 8'hDB;
            21: init_cmd = 8'h40;  22: init_cmd = 8'hA4;  23: init_cmd = 8'hA6;
            24: init_cmd = 8'hAF;
            default: init_cmd = 8'hE3;   // NOP
        endcase
    endfunction

    // 5x7 font, five columns packed left to right
    function [39:0] glyph(input [4:0] c);
        case (c)
             0: glyph = 40'h3E5149453E;   // 0
             1: glyph = 40'h00427F4000;   // 1
             2: glyph = 40'h4261514946;   // 2
             3: glyph = 40'h2141454B31;   // 3
             4: glyph = 40'h1814127F10;   // 4
             5: glyph = 40'h2745454539;   // 5
             6: glyph = 40'h3C4A494930;   // 6
             7: glyph = 40'h0171090503;   // 7
             8: glyph = 40'h3649494936;   // 8
             9: glyph = 40'h064949291E;   // 9
            11: glyph = 40'h4649494931;   // S
            12: glyph = 40'h0708700807;   // Y
            13: glyph = 40'h01017F0101;   // T
            14: glyph = 40'h7F49494941;   // E
            15: glyph = 40'h7F020C027F;   // M
            16: glyph = 40'h0036360000;   // :
            17: glyph = 40'h3E4141413E;   // O
            18: glyph = 40'h7F08142241;   // K
            19: glyph = 40'h7F09192946;   // R
            20: glyph = 40'h3E41414122;   // C
            21: glyph = 40'h7F0408107F;   // N
            22: glyph = 40'h7F09090901;   // F
            23: glyph = 40'h7F09090906;   // P
            24: glyph = 40'h3E4149497A;   // G
            25: glyph = 40'h7E1111117E;   // A
            26: glyph = 40'h0808080808;   // -
            27: glyph = 40'h00417F4100;   // I  (FIX: was missing)
            default: glyph = 40'h0000000000;   // space
        endcase
    endfunction

    // Scrolling banner "FPGA INFO-SYS   "
    function [4:0] banner(input [3:0] i);
        case (i)
             0: banner = 22;   1: banner = 23;   2: banner = 24;   3: banner = 25;
             4: banner = 10;   5: banner = 27;   // FIX: was 1 (digit one)
             6: banner = 21;   7: banner = 22;   8: banner = 17;   9: banner = 26;
            10: banner = 11;  11: banner = 12;  12: banner = 11;
            default: banner = 10;
        endcase
    endfunction

    // ---------------- 3. Renderer ----------------
    reg [2:0] page_idx = 0;
    reg [6:0] col_idx  = 0;

    wire [4:0] char_slot = col_idx / 6;
    wire [2:0] char_col  = col_idx % 6;
    wire [3:0] banner_pos = char_slot[3:0] + scroll_idx;

    reg [4:0]  char_code;
    reg [39:0] bitmap;
    reg [7:0]  pixel_byte;

    always @(*) begin
        char_code = 10;
        case (page_idx)
            3'd0: case (char_slot)          // FPGA SYSTEM
                 0: char_code = 22;   1: char_code = 23;   2: char_code = 24;
                 3: char_code = 25;   5: char_code = 11;   6: char_code = 12;
                 7: char_code = 11;   8: char_code = 13;   9: char_code = 14;
                10: char_code = 15;
                default: char_code = 10;
            endcase
            3'd2: case (char_slot)          // CNT: XXX
                 0: char_code = 20;   1: char_code = 21;   2: char_code = 13;
                 3: char_code = 16;
                 5: char_code = bcd_hundreds;
                 6: char_code = bcd_tens;
                 7: char_code = bcd_ones;
                default: char_code = 10;
            endcase
            3'd4: case (char_slot)          // SYS: OK / SYS: ERR
                 0: char_code = 11;   1: char_code = 12;   2: char_code = 11;
                 3: char_code = 16;
                 5: char_code = fault_s ? 5'd14 : 5'd17;
                 6: char_code = fault_s ? 5'd19 : 5'd18;
                 7: char_code = fault_s ? 5'd19 : 5'd10;
                default: char_code = 10;
            endcase
            3'd6: if (char_slot < 16) char_code = banner(banner_pos);
            default: char_code = 10;
        endcase

        bitmap = glyph(char_code);
        pixel_byte = 8'h00;
        if (col_idx < 126) begin
            case (char_col)
                0: pixel_byte = bitmap[39:32];
                1: pixel_byte = bitmap[31:24];
                2: pixel_byte = bitmap[23:16];
                3: pixel_byte = bitmap[15:8];
                4: pixel_byte = bitmap[7:0];
                default: pixel_byte = 8'h00;
            endcase
        end
    end

    // ---------------- 4. Control FSM and SPI ----------------
    localparam [3:0] S_RESET_LOW = 0, S_RESET_HIGH = 1, S_INIT_LOAD = 2,
                     S_INIT_WAIT = 3, S_FRAME_START = 4, S_FETCH_PIXEL = 5,
                     S_WAIT_PIXEL = 6, S_SPI_START = 7, S_SPI_SHIFT = 8,
                     S_SPI_DONE = 9;

    reg [3:0]  state = S_RESET_LOW, return_state = S_INIT_LOAD;
    reg [16:0] delay_cnt = 0;
    reg [4:0]  init_idx  = 0;
    reg [4:0]  spi_cnt   = 0;
    reg [7:0]  shift_reg = 0;
    reg [2:0]  bit_cnt   = 0;
    reg        sclk_reg  = 1'b0, cs_reg = 1'b1, dc_reg = 1'b0;

    // FIX: divider restarts at each byte, so CS setup is always 32 clocks
    wire spi_tick = (spi_cnt == 5'd31);

    assign oled_cs   = cs_reg;
    assign oled_sclk = sclk_reg;
    assign oled_mosi = shift_reg[7];    // MSB first
    assign oled_dc   = dc_reg;

    always @(posedge clk) begin
        if (rst_s) begin
            state <= S_RESET_LOW;
            oled_res <= 1'b0;  cs_reg <= 1'b1;  sclk_reg <= 1'b0;  dc_reg <= 1'b0;
            delay_cnt <= 0;    init_idx <= 0;   page_idx <= 0;     col_idx <= 0;
            spi_cnt <= 0;
        end else begin
            spi_cnt <= spi_cnt + 5'd1;
            case (state)
                S_RESET_LOW: begin
                    oled_res <= 1'b0;
                    if (delay_cnt == 100_000) begin
                        delay_cnt <= 0;
                        oled_res  <= 1'b1;
                        state     <= S_RESET_HIGH;
                    end else
                        delay_cnt <= delay_cnt + 1'b1;
                end
                S_RESET_HIGH:
                    if (delay_cnt == 100_000) begin
                        delay_cnt <= 0;
                        init_idx  <= 0;
                        state     <= S_INIT_LOAD;
                    end else
                        delay_cnt <= delay_cnt + 1'b1;
                S_INIT_LOAD:
                    if (init_idx < 25) begin
                        dc_reg       <= 1'b0;
                        shift_reg    <= init_cmd(init_idx);
                        return_state <= S_INIT_WAIT;
                        state        <= S_SPI_START;
                    end else
                        state <= S_FRAME_START;
                S_INIT_WAIT: begin
                    init_idx <= init_idx + 5'd1;
                    state    <= S_INIT_LOAD;
                end
                S_FRAME_START: begin
                    page_idx <= 0;
                    col_idx  <= 0;
                    state    <= S_FETCH_PIXEL;
                end
                S_FETCH_PIXEL: begin
                    dc_reg       <= 1'b1;
                    shift_reg    <= pixel_byte;
                    return_state <= S_WAIT_PIXEL;
                    state        <= S_SPI_START;
                end
                S_WAIT_PIXEL: begin
                    col_idx <= col_idx + 7'd1;          // 127 wraps to 0
                    state   <= S_FETCH_PIXEL;
                    if (col_idx == 127) begin
                        page_idx <= page_idx + 3'd1;    // 7 wraps to 0
                        if (page_idx == 7) state <= S_FRAME_START;
                    end
                end
                S_SPI_START: begin
                    cs_reg   <= 1'b0;
                    sclk_reg <= 1'b0;
                    bit_cnt  <= 3'd7;
                    spi_cnt  <= 0;
                    state    <= S_SPI_SHIFT;
                end
                S_SPI_SHIFT:
                    if (spi_tick) begin
                        if (!sclk_reg)
                            sclk_reg <= 1'b1;           // display samples MOSI
                        else begin
                            sclk_reg <= 1'b0;
                            if (bit_cnt == 0)
                                state <= S_SPI_DONE;
                            else begin
                                bit_cnt   <= bit_cnt - 3'd1;
                                shift_reg <= {shift_reg[6:0], 1'b0};
                            end
                        end
                    end
                S_SPI_DONE:
                    if (spi_tick) begin
                        cs_reg <= 1'b1;
                        state  <= return_state;
                    end
                default: state <= S_RESET_LOW;
            endcase
        end
    end
endmodule
