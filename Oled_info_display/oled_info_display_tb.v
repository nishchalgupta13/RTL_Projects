`timescale 1ns / 1ps

module tb_oled_info_display;
    reg  clk = 1'b0, rst = 1'b1, sys_fault = 1'b0;
    wire oled_cs, oled_sclk, oled_mosi, oled_dc, oled_res;

    oled_info_display #(.CLK_FREQ(1000)) uut (
        .clk(clk), .rst(rst), .sys_fault(sys_fault),
        .oled_cs(oled_cs), .oled_sclk(oled_sclk), .oled_mosi(oled_mosi),
        .oled_dc(oled_dc), .oled_res(oled_res)
    );

    always #5 clk = ~clk;

    // SPI receiver: rebuilds bytes and stores each frame
    reg [7:0] rx = 0;
    reg [7:0] frame [0:1023];
    integer bits = 0, cmds = 0, addr = 0, frames = 0, errors = 0;

    always @(posedge oled_sclk) if (!oled_cs) begin
        rx = {rx[6:0], oled_mosi};
        bits = bits + 1;
        if (bits == 8) begin
            bits = 0;
            if (!oled_dc) cmds = cmds + 1;
            else begin
                frame[addr] = rx;
                if (addr == 1023) begin addr = 0; frames = frames + 1; end
                else addr = addr + 1;
            end
        end
    end

    // Read 5 columns of a character cell
    function [39:0] cell_at(input integer page, input integer slot);
        integer i, base;
        begin
            base = page * 128 + slot * 6;
            for (i = 0; i < 5; i = i + 1)
                cell_at[39 - 8*i -: 8] = frame[base + i];
        end
    endfunction

    task check(input ok, input [255:0] name);
        begin
            $display("%0s: %0s", ok ? "PASS" : "FAIL", name);
            if (!ok) errors = errors + 1;
        end
    endtask

    initial begin
        #50 rst = 1'b0;
        @(posedge clk);
        check(oled_res === 1'b0, "reset held low");
        @(posedge oled_res);

        wait (frames == 1);
        check(cmds == 25, "25 init commands");
        check(cell_at(0, 0) == 40'h7F09090901, "header starts with F");
        check(cell_at(4, 5) == 40'h3E4141413E &&
              cell_at(4, 6) == 40'h7F08142241, "status shows OK");

        sys_fault = 1'b1;
        wait (frames == 2);
        check(cell_at(4, 5) == 40'h7F49494941 &&
              cell_at(4, 6) == 40'h7F09192946 &&
              cell_at(4, 7) == 40'h7F09192946, "status shows ERR");

        sys_fault = 1'b0;
        wait (frames == 3);
        check(cell_at(4, 5) == 40'h3E4141413E, "status returns to OK");

        if (errors == 0) $display("All checks passed");
        else             $display("%0d check(s) failed", errors);
        $finish;
    end

    initial begin   // watchdog
        #100_000_000 $display("FAIL: timeout");
        $finish;
    end
endmodule
