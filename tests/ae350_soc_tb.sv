// SPDX-License-Identifier: GPL-3.0-only
`timescale 1ns/1ps

// AHB-Lite master standing in for one AE350 port. push() queues transfers;
// run() issues them back to back, each address phase overlapping the
// previous data phase, and records each transfer's read data and response.
module tb_ahb_master #(
    parameter integer DW = 32
) (
    input  wire          clk,
    input  wire          hready,
    input  wire          hresp,
    input  wire [DW-1:0] hrdata,
    output reg  [31:0]   haddr,
    output reg  [1:0]    htrans,
    output reg           hwrite,
    output reg  [2:0]    hsize,
    output reg  [DW-1:0] hwdata
);
    localparam integer MAX = 128;
    reg [31:0] q_addr [0:MAX-1];
    reg q_write [0:MAX-1];
    reg [2:0] q_size [0:MAX-1];
    reg [DW-1:0] q_wdata [0:MAX-1];
    reg q_seq [0:MAX-1];
    reg [DW-1:0] r_data [0:MAX-1];
    reg r_err [0:MAX-1];
    integer count = 0;

    initial begin
        haddr = 32'd0;
        htrans = 2'b00;
        hwrite = 1'b0;
        hsize = 3'd2;
        hwdata = {DW{1'b0}};
    end

    task clear;
        count = 0;
    endtask

    task push(input [31:0] addr, input write, input [2:0] size,
              input [DW-1:0] data, input seq);
        begin
            q_addr[count] = addr;
            q_write[count] = write;
            q_size[count] = size;
            q_wdata[count] = data;
            q_seq[count] = seq;
            count = count + 1;
        end
    endtask

    task drive_address(input integer index);
        if (index < count) begin
            haddr = q_addr[index];
            htrans = q_seq[index] ? 2'b11 : 2'b10;
            hwrite = q_write[index];
            hsize = q_size[index];
        end else begin
            htrans = 2'b00;
            hwrite = 1'b0;
        end
    endtask

    task run;
        integer next;
        integer data;
        integer cycles;
        reg done;
        begin
            next = 0;
            data = -1;
            cycles = 0;
            done = 1'b0;
            @(negedge clk);
            drive_address(0);
            while (!done) begin
                @(posedge clk);
                cycles = cycles + 1;
                if (cycles > 200000)
                    $fatal(1, "AHB transfer %0d timed out", data);
                if (hready === 1'b1) begin
                    if (data >= 0) begin
                        r_data[data] = hrdata;
                        r_err[data] = hresp;
                    end
                    if (next >= count) begin
                        done = 1'b1;
                    end else begin
                        data = next;
                        next = next + 1;
                        @(negedge clk);
                        drive_address(next);
                        if (q_write[data])
                            hwdata = q_wdata[data];
                    end
                end
            end
        end
    endtask

    task expect_ok(input integer index, input [DW-1:0] value);
        if (r_err[index] !== 1'b0 || r_data[index] !== value)
            $fatal(1, "transfer %0d at %08x: got %x err %b, expected %x",
                   index, q_addr[index], r_data[index], r_err[index], value);
    endtask

    task expect_write_ok(input integer index);
        if (r_err[index] !== 1'b0)
            $fatal(1, "write %0d at %08x got an ERROR response", index,
                   q_addr[index]);
    endtask

    task expect_error(input integer index);
        if (r_err[index] !== 1'b1)
            $fatal(1, "transfer %0d at %08x was not given an ERROR response",
                   index, q_addr[index]);
    endtask
endmodule

// Gowin's ODDR for simulation: both inputs are registered on the rising
// edge; Q0 then gives D0 for the high half of the clock and D1 for the low
// half.
module ODDR #(
    parameter TXCLK_POL = 1'b0,
    parameter INIT = 1'b0
) (
    input  wire D0,
    input  wire D1,
    input  wire TX,
    input  wire CLK,
    output reg  Q0 = INIT,
    output wire Q1
);
    reg d1 = INIT;
    assign Q1 = 1'b0;
    always @(posedge CLK) begin
        Q0 <= D0;
        d1 <= D1;
    end
    always @(negedge CLK)
        Q0 <= d1;
endmodule

// Stand-in for the HDMI transmitter, which iverilog cannot elaborate:
// hdl-util's packet_picker, packet_assembler and audio_sample_packet use array
// slices, a part select on an array parity and constant selects inside
// always_* processes, none of which its front end builds. Only the
// transmitter's raster contract matters to this testbench, and that is where
// the video unit takes its hcnt and vcnt from (PROT-009), so this carries
// fpga/hdmi/hdmi.sv's parameters and ports and nothing else: a free-running
// 1650x750 frame on clk_pixel presented on cx/cy exactly as the transmitter
// presents it, and tmds tied low. The colour for cx is the one sent out in the
// next clock, which is the contract video.sv leads by four. tests/video_tb.sv
// checks the video unit's RGB against cx/cy pixel by pixel; what this level
// checks is that the raster drives the frame-buffer fetches.
module hdmi #(
    parameter int VIDEO_ID_CODE = 1,
    parameter bit IT_CONTENT = 1'b1,
    parameter int BIT_WIDTH = VIDEO_ID_CODE < 4 ? 10 : VIDEO_ID_CODE == 4 ? 11 : 12,
    parameter int BIT_HEIGHT = VIDEO_ID_CODE == 16 ? 11 : 10,
    parameter bit DVI_OUTPUT = 1'b0,
    parameter real VIDEO_REFRESH_RATE = 59.94,
    parameter int AUDIO_BIT_WIDTH = 16,
    parameter bit [8*8-1:0] VENDOR_NAME = {"Unknown", 8'd0},
    parameter bit [8*16-1:0] PRODUCT_DESCRIPTION = {"FPGA", 96'd0},
    parameter bit [7:0] SOURCE_DEVICE_INFORMATION = 8'h00,
    parameter int START_X = 0,
    parameter int START_Y = 0
) (
    input  wire        clk_pixel_x5,
    input  wire        clk_pixel,
    input  wire        clk_audio,
    input  wire        audio_rate_48k,
    input  wire        reset,
    input  wire [23:0] rgb,
    input  wire [AUDIO_BIT_WIDTH-1:0] audio_sample_word [1:0],
    output reg  [2:0]  tmds,
    output reg         tmds_clock,
    output reg  [BIT_WIDTH-1:0]  cx,
    output reg  [BIT_HEIGHT-1:0] cy,
    // Present for the same reason as the parameters: the wrapper connects what
    // it connects, and a port the real transmitter grows must not be silently
    // absorbed here.
    output wire [BIT_WIDTH-1:0]  frame_width,
    output wire [BIT_HEIGHT-1:0] frame_height,
    output wire [BIT_WIDTH-1:0]  screen_width,
    output wire [BIT_HEIGHT-1:0] screen_height
);
    localparam integer FRAME_WIDTH = 1650;
    localparam integer FRAME_HEIGHT = 750;

    // VIDEO_ID_CODE 4's geometry, the only mode this stub models.
    assign frame_width = FRAME_WIDTH;
    assign frame_height = FRAME_HEIGHT;
    assign screen_width = 1280;
    assign screen_height = 720;

    // video.sv fixes its timing at VIDEO_ID_CODE 4's 1280x720, so that is the
    // only frame this stub can honestly model; hdmi_silent instantiates it with
    // 4. Any other mode fails rather than quietly presenting a raster the video
    // unit does not expect.
    generate
        if (VIDEO_ID_CODE != 4)
            initial $fatal(1, "the hdmi stub models VIDEO_ID_CODE 4 only");
    endgenerate

    initial begin
        cx = START_X;
        cy = START_Y;
        tmds = 3'd0;
        tmds_clock = 1'b0;
    end

    // The transmitter's own counter, and the shape that matters here: cx is the
    // pixel to be generated in this clock and sent out in the next.
    always @(posedge clk_pixel) begin
        if (reset) begin
            cx <= START_X;
            cy <= START_Y;
        end else begin
            cx <= cx == FRAME_WIDTH - 1 ? {BIT_WIDTH{1'b0}} : cx + 1'b1;
            cy <= cx == FRAME_WIDTH - 1
                ? (cy == FRAME_HEIGHT - 1 ? {BIT_HEIGHT{1'b0}} : cy + 1'b1)
                : cy;
        end
    end
endmodule

// Stand-ins for the HDMI output buffers, which only exist in the vendor's
// libraries.
module ELVDS_OBUF (
    input  wire I,
    output wire O,
    output wire OB
);
    assign O = I;
    assign OB = !I;
endmodule

module IOBUF (
    input wire I,
    input wire OEN,
    inout wire IO,
    output wire O
);
    assign IO = OEN ? 1'bz : I;
    assign O = IO;
endmodule

module ae350_soc_tb #(
    // 0: every port, register and UART path, the receiver included. 1: the
    // NOBOOT report and the CPU taking the UART over from it.
    parameter integer TEST = 0
);
    localparam integer NOBOOT_BITS = 15;
    localparam integer UART_DIV2 = 75;
    localparam integer RX_DEPTH = 512;
    localparam real BIT_NS = 500.0; // 2,000,000 baud
    // The bus clock is 75 MHz, as on the board, so the SDRAM model's
    // timing checks hold the controller to the real nanoseconds.
    reg clk = 1'b0;
    wire tx;
    reg rx = 1'b1;
    always #6.667 clk = ~clk;
    reg pix_clk = 1'b0;
    always #6.734 pix_clk = ~pix_clk; // 74.25 MHz

    wire sdram_clk;
    wire sdram_cs_n;
    wire sdram_ras_n;
    wire sdram_cas_n;
    wire sdram_we_n;
    wire [1:0] sdram_ba;
    wire [12:0] sdram_a;
    wire [1:0] sdram_dqm;
    wire [15:0] sdram_dq;
    tri1 usb_sda, usb_scl;
    wire [3:0] pmod0_dac;
    wire spk_bclk, spk_lrck, spk_din, spk_on;

    ae350_soc_top #(.NOBOOT_BITS(NOBOOT_BITS), .SDRAM_INIT_CYCLES(100)) dut (
        .sys_clk(clk),
        .uart_tx(tx),
        .uart_rx(rx),
        .sdram_clk(sdram_clk),
        .sdram_cs_n(sdram_cs_n),
        .sdram_ras_n(sdram_ras_n),
        .sdram_cas_n(sdram_cas_n),
        .sdram_we_n(sdram_we_n),
        .sdram_ba(sdram_ba),
        .sdram_a(sdram_a),
        .sdram_dqm(sdram_dqm),
        .sdram_dq(sdram_dq),
        .tmds_clk_p(),
        .tmds_clk_n(),
        .tmds_d_p(),
        .tmds_d_n(),
        .usb_sda(usb_sda),
        .usb_scl(usb_scl),
        .pmod0_dac(pmod0_dac),
        .spk_bclk(spk_bclk), .spk_lrck(spk_lrck),
        .spk_din(spk_din), .spk_on(spk_on)
    );

    sdram_model chip (
        .clk(sdram_clk),
        .cs_n(sdram_cs_n),
        .ras_n(sdram_ras_n),
        .cas_n(sdram_cas_n),
        .we_n(sdram_we_n),
        .ba(sdram_ba),
        .a(sdram_a),
        .dqm(sdram_dqm),
        .dq(sdram_dq)
    );

    wire rom_ready = dut.rom_ready;
    wire [31:0] rom_rdata = dut.rom_rdata;
    wire ram_ready = dut.ram_ready;
    wire ram_resp = dut.ram_resp;
    wire [63:0] ram_rdata = dut.ram_rdata;
    wire exts_ready = dut.exts_ready;
    wire exts_resp = dut.exts_resp;
    wire [31:0] exts_rdata = dut.exts_rdata;

    wire [31:0] rom_haddr;
    wire [1:0] rom_htrans;
    wire rom_hwrite;
    wire [2:0] rom_hsize;
    wire [31:0] rom_hwdata;
    wire [31:0] ram_haddr;
    wire [1:0] ram_htrans;
    wire ram_hwrite;
    wire [2:0] ram_hsize;
    wire [63:0] ram_hwdata;
    wire [31:0] ext_haddr;
    wire [1:0] ext_htrans;
    wire ext_hwrite;
    wire [2:0] ext_hsize;
    wire [31:0] ext_hwdata;
    wire ext_hsel = ext_htrans[1];

    tb_ahb_master #(.DW(32)) rom_m (
        .clk(clk), .hready(rom_ready), .hresp(1'b0), .hrdata(rom_rdata),
        .haddr(rom_haddr), .htrans(rom_htrans), .hwrite(rom_hwrite),
        .hsize(rom_hsize), .hwdata(rom_hwdata)
    );
    tb_ahb_master #(.DW(64)) ram_m (
        .clk(clk), .hready(ram_ready), .hresp(ram_resp), .hrdata(ram_rdata),
        .haddr(ram_haddr), .htrans(ram_htrans), .hwrite(ram_hwrite),
        .hsize(ram_hsize), .hwdata(ram_hwdata)
    );
    tb_ahb_master #(.DW(32)) ext_m (
        .clk(clk), .hready(exts_ready), .hresp(exts_resp), .hrdata(exts_rdata),
        .haddr(ext_haddr), .htrans(ext_htrans), .hwrite(ext_hwrite),
        .hsize(ext_hsize), .hwdata(ext_hwdata)
    );

    // HPROT[0] the RAM master drives: 1 data, 0 instruction fetch.
    reg ram_data = 1'b1;
    wire [3:0] ram_prot = {3'b001, ram_data};

    reg [31:0] image [0:8191];
    initial $readmemh("build/firmware/boot/boot.hex", image);

    // Bit n of a frame (0 the start bit, 9 the stop bit) is sampled at its
    // middle, (2n + 1) * UART_DIV2 / 4 clocks after the start edge, which
    // checks the alternating 37 and 38 clock bits average out.
    task automatic receive_byte(input [7:0] expected);
        reg [7:0] value;
        integer bit_index;
        integer elapsed;
        begin
            wait (tx == 1'b0);
            elapsed = UART_DIV2 / 4;
            repeat (elapsed) @(posedge clk);
            if (tx !== 1'b0) $fatal(1, "missing UART start bit");
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                repeat ((2 * bit_index + 3) * UART_DIV2 / 4 - elapsed) @(posedge clk);
                elapsed = (2 * bit_index + 3) * UART_DIV2 / 4;
                value[bit_index] = tx;
            end
            repeat (19 * UART_DIV2 / 4 - elapsed) @(posedge clk);
            if (tx !== 1'b1) $fatal(1, "missing UART stop bit");
            if (value !== expected)
                $fatal(1, "UART byte mismatch: got %02x, expected %02x", value, expected);
        end
    endtask

    task automatic receive_text(input [8*64-1:0] text, input integer length);
        integer index;
        for (index = length - 1; index >= 0; index = index - 1)
            receive_byte(text[8 * index +: 8]);
    endtask

    function [7:0] hex_char(input [3:0] value);
        hex_char = (value < 4'd10) ? ("0" + value) : ("a" + value - 4'd10);
    endfunction

    task automatic receive_hex(input [31:0] value);
        integer nibble;
        for (nibble = 7; nibble >= 0; nibble = nibble - 1)
            receive_byte(hex_char(value >> (4 * nibble)));
    endtask

    task automatic receive_noboot(input [31:0] rom, input [31:0] last,
                                  input [31:0] ram, input [31:0] ext,
                                  input [31:0] raml, input [31:0] state,
                                  input [31:0] e1, input [31:0] el);
        begin
            receive_text("NOBOOT ROM=", 11);
            receive_hex(rom);
            receive_text(" LAST=", 6);
            receive_hex(last);
            receive_text(" RAM=", 5);
            receive_hex(ram);
            receive_text(" EXT=", 5);
            receive_hex(ext);
            receive_text(" RAML=", 6);
            receive_hex(raml);
            receive_text(" ST=", 4);
            receive_hex(state);
            receive_text(" S1=", 4);
            receive_hex(e1);
            receive_text(" SL=", 4);
            receive_hex(el);
            receive_byte(8'h0d);
            receive_byte(8'h0a);
        end
    endtask

    // Drive one 8N1 frame on the receive pin, asynchronously to the bus
    // clock, with each bit bit_ns long. stop 0 sends a low stop bit.
    task automatic send_byte(input [7:0] value, input stop, input real bit_ns);
        integer bit_index;
        begin
            rx = 1'b0;
            #(bit_ns);
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                rx = value[bit_index];
                #(bit_ns);
            end
            rx = stop;
            #(bit_ns);
            rx = 1'b1;
            if (!stop)
                #(bit_ns);
        end
    endtask

    task automatic expect_quiet(input integer cycles);
        integer count;
        for (count = 0; count < cycles; count = count + 1) begin
            @(posedge clk);
            if (tx !== 1'b1)
                $fatal(1, "unexpected UART output");
        end
    endtask

    task test_rom;
        integer index;
        begin
            rom_m.clear();
            for (index = 0; index < 16; index = index + 1)
                rom_m.push(32'h80000000 + 4 * index, 1'b0, 3'd2, 0, index != 0);
            rom_m.push(32'h80007ffc, 1'b0, 3'd2, 0, 1'b0);
            rom_m.push(32'h80008000, 1'b0, 3'd2, 0, 1'b0);
            rom_m.push(32'h80000400, 1'b0, 3'd2, 0, 1'b0);
            rom_m.run();
            for (index = 0; index < 16; index = index + 1)
                rom_m.expect_ok(index, image[index]);
            rom_m.expect_ok(16, image[8191]);
            rom_m.expect_ok(17, image[0]);
            rom_m.expect_ok(18, image[256]);
            if (image[0] === 32'd0 || image[0] === 32'hx)
                $fatal(1, "firmware image is missing");
            $display("PASS: ROM port returns the firmware image, back to back");
        end
    endtask

    task test_ram;
        integer index;
        begin
            ram_m.clear();
            ram_m.push(32'h60000000, 1'b1, 3'd3, 64'h0123456789abcdef, 1'b0); // 0
            ram_m.push(32'h60000008, 1'b1, 3'd2, 64'h55555555_deadbeef, 1'b0);
            ram_m.push(32'h6000000c, 1'b1, 3'd2, 64'hcafef00d_aaaaaaaa, 1'b0);
            for (index = 0; index < 8; index = index + 1)                    // 3-10
                ram_m.push(32'h60000010 + index, 1'b1, 3'd0,
                           {8{8'hee}} ^ ({8{8'hee}} & (64'hff << (8 * index))) |
                           ((64'h10 + index) << (8 * index)), 1'b0);
            ram_m.push(32'h60000018, 1'b1, 3'd3, 64'hffffffff_ffffffff, 1'b0); // 11
            ram_m.push(32'h60000018, 1'b1, 3'd1, 64'h00000000_00001122, 1'b0);
            ram_m.push(32'h6000001e, 1'b1, 3'd1, 64'h3344eeee_eeeeeeee, 1'b0);
            ram_m.push(32'h6000fff8, 1'b1, 3'd3, 64'hfedcba98_76543210, 1'b0);
            ram_m.push(32'h00000000, 1'b1, 3'd3, 64'h11111111_11111111, 1'b0); // 15
            ram_m.push(32'h60010000, 1'b1, 3'd3, 64'h22222222_22222222, 1'b0);
            ram_m.push(32'h60000000, 1'b0, 3'd3, 0, 1'b0);                    // 17
            ram_m.push(32'h60000008, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(32'h60000010, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(32'h60000018, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(32'h6000fff8, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(32'h80000000, 1'b0, 3'd3, 0, 1'b0);                    // 22
            ram_m.push(32'h60000020, 1'b1, 3'd3, 64'ha1a2a3a4_a5a6a7a8, 1'b0);
            ram_m.push(32'h60000020, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(32'h60000020, 1'b1, 3'd2, 64'h00000000_b1b2b3b4, 1'b0);
            ram_m.push(32'h60000020, 1'b0, 3'd2, 0, 1'b0);                    // 26
            ram_m.run();
            for (index = 0; index <= 14; index = index + 1)
                ram_m.expect_write_ok(index);
            ram_m.expect_error(15);
            ram_m.expect_error(16);
            ram_m.expect_ok(17, 64'h0123456789abcdef);
            ram_m.expect_ok(18, 64'hcafef00d_deadbeef);
            ram_m.expect_ok(19, 64'h17161514_13121110);
            ram_m.expect_ok(20, 64'h3344ffff_ffff1122);
            ram_m.expect_ok(21, 64'hfedcba98_76543210);
            ram_m.expect_error(22);
            ram_m.expect_write_ok(23);
            ram_m.expect_ok(24, 64'ha1a2a3a4_a5a6a7a8);
            ram_m.expect_write_ok(25);
            ram_m.expect_ok(26, 64'ha1a2a3a4_b1b2b3b4);
            // Instruction fetches: zero with OKAY outside the window.
            ram_data = 1'b0;
            ram_m.clear();
            ram_m.push(32'h00000018, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(32'h00000000, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(32'h60000020, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(32'h80000000, 1'b0, 3'd2, 0, 1'b0);
            ram_m.run();
            ram_m.expect_ok(0, 64'd0);
            ram_m.expect_ok(1, 64'd0);
            ram_m.expect_ok(2, 64'ha1a2a3a4_b1b2b3b4);
            ram_m.expect_ok(3, 64'd0);
            ram_data = 1'b1;
            $display("PASS: RAM port byte lanes, ERROR outside 0x6000xxxx, read after write, fetches outside read zero");
        end
    endtask

    // The SDRAM window at 0x40000000 (32 MiB). No two rows used here share
    // a slot in the model's storage while both are still to be read.
    localparam [31:0] S = 32'h40000000;
    task test_sdram;
        integer index;
        integer refreshes;
        begin
            ram_m.clear();
            ram_m.push(S + 32'h00, 1'b1, 3'd3, 64'h0123456789abcdef, 1'b0); // 0
            ram_m.push(S + 32'h08, 1'b1, 3'd2, 64'h55555555_deadbeef, 1'b0);
            ram_m.push(S + 32'h0c, 1'b1, 3'd2, 64'hcafef00d_aaaaaaaa, 1'b0);
            for (index = 0; index < 8; index = index + 1)                    // 3-10
                ram_m.push(S + 32'h10 + index, 1'b1, 3'd0,
                           {8{8'hee}} ^ ({8{8'hee}} & (64'hff << (8 * index))) |
                           ((64'h10 + index) << (8 * index)), 1'b0);
            ram_m.push(S + 32'h18, 1'b1, 3'd3, 64'hffffffff_ffffffff, 1'b0); // 11
            ram_m.push(S + 32'h18, 1'b1, 3'd1, 64'h00000000_00001122, 1'b0);
            ram_m.push(S + 32'h1e, 1'b1, 3'd1, 64'h3344eeee_eeeeeeee, 1'b0);
            ram_m.push(S + 32'h1fffff8, 1'b1, 3'd3, 64'hfedcba98_76543210, 1'b0);
            ram_m.push(32'h42000000, 1'b1, 3'd3, 64'h22222222_22222222, 1'b0); // 15
            ram_m.push(S + 32'h00, 1'b0, 3'd3, 0, 1'b0);                      // 16
            ram_m.push(S + 32'h08, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(S + 32'h10, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(S + 32'h18, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(S + 32'h1fffff8, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(32'h42000000, 1'b0, 3'd3, 0, 1'b0);                    // 21
            // A cache-line fill that starts mid-line and wraps.
            ram_m.push(S + 32'h110, 1'b1, 3'd3, 64'h11111111_11111111, 1'b0); // 22
            ram_m.push(S + 32'h118, 1'b1, 3'd3, 64'h22222222_22222222, 1'b0);
            ram_m.push(S + 32'h100, 1'b1, 3'd3, 64'h33333333_33333333, 1'b0);
            ram_m.push(S + 32'h108, 1'b1, 3'd3, 64'h44444444_44444444, 1'b0);
            ram_m.push(S + 32'h110, 1'b0, 3'd3, 0, 1'b0);                     // 26
            ram_m.push(S + 32'h118, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(S + 32'h100, 1'b0, 3'd3, 0, 1'b1);
            ram_m.push(S + 32'h108, 1'b0, 3'd3, 0, 1'b1);
            // A write to the buffered line, then reads of it.
            ram_m.push(S + 32'h108, 1'b1, 3'd2, 64'h00000000_b1b2b3b4, 1'b0); // 30
            ram_m.push(S + 32'h108, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'h100, 1'b0, 3'd3, 0, 1'b0);
            // Each bank, another row, and a row with bits on in every half.
            ram_m.push(S + 32'h400, 1'b1, 3'd3, 64'ha1a1a1a1_a1a1a1a1, 1'b0); // 33
            ram_m.push(S + 32'h800, 1'b1, 3'd3, 64'ha2a2a2a2_a2a2a2a2, 1'b0);
            ram_m.push(S + 32'hc00, 1'b1, 3'd3, 64'ha3a3a3a3_a3a3a3a3, 1'b0);
            ram_m.push(S + 32'h1000, 1'b1, 3'd3, 64'ha4a4a4a4_a4a4a4a4, 1'b0);
            ram_m.push(S + 32'ha521f8, 1'b1, 3'd3, 64'ha5a5a5a5_a5a5a5a5, 1'b0);
            ram_m.push(S + 32'h400, 1'b0, 3'd3, 0, 1'b0);                     // 38
            ram_m.push(S + 32'h800, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'hc00, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'h1000, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'ha521f8, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'h00, 1'b0, 3'd3, 0, 1'b0);                      // 43
            ram_m.run();
            for (index = 0; index <= 14; index = index + 1)
                ram_m.expect_write_ok(index);
            ram_m.expect_error(15);
            ram_m.expect_ok(16, 64'h0123456789abcdef);
            ram_m.expect_ok(17, 64'hcafef00d_deadbeef);
            ram_m.expect_ok(18, 64'h17161514_13121110);
            ram_m.expect_ok(19, 64'h3344ffff_ffff1122);
            ram_m.expect_ok(20, 64'hfedcba98_76543210);
            ram_m.expect_error(21);
            ram_m.expect_ok(26, 64'h11111111_11111111);
            ram_m.expect_ok(27, 64'h22222222_22222222);
            ram_m.expect_ok(28, 64'h33333333_33333333);
            ram_m.expect_ok(29, 64'h44444444_44444444);
            ram_m.expect_write_ok(30);
            ram_m.expect_ok(31, 64'h44444444_b1b2b3b4);
            ram_m.expect_ok(32, 64'h33333333_33333333);
            ram_m.expect_ok(38, 64'ha1a1a1a1_a1a1a1a1);
            ram_m.expect_ok(39, 64'ha2a2a2a2_a2a2a2a2);
            ram_m.expect_ok(40, 64'ha3a3a3a3_a3a3a3a3);
            ram_m.expect_ok(41, 64'ha4a4a4a4_a4a4a4a4);
            ram_m.expect_ok(42, 64'ha5a5a5a5_a5a5a5a5);
            ram_m.expect_ok(43, 64'h0123456789abcdef);
            // Idle long enough for several refreshes, then read back.
            refreshes = chip.refreshes;
            repeat (4 * 525) @(posedge clk);
            if (chip.refreshes - refreshes < 3)
                $fatal(1, "SDRAM not refreshed while idle");
            ram_m.clear();
            ram_m.push(S + 32'h1fffff8, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'h108, 1'b0, 3'd3, 0, 1'b0);
            ram_m.run();
            ram_m.expect_ok(0, 64'hfedcba98_76543210);
            ram_m.expect_ok(1, 64'h44444444_b1b2b3b4);
            // Instruction fetches: from the SDRAM, and zero beyond it.
            ram_data = 1'b0;
            ram_m.clear();
            ram_m.push(32'h42000000, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'h110, 1'b0, 3'd3, 0, 1'b0);
            ram_m.push(S + 32'h118, 1'b0, 3'd3, 0, 1'b1);
            ram_m.run();
            ram_m.expect_ok(0, 64'd0);
            ram_m.expect_ok(1, 64'h11111111_11111111);
            ram_m.expect_ok(2, 64'h22222222_22222222);
            ram_data = 1'b1;
            // Address lines: a doubleword at 0 and at each one-hot address
            // from bit 3 to bit 24, each holding its own address.
            ram_m.clear();
            ram_m.push(S, 1'b1, 3'd3, {32'h5a5a5a5a, S}, 1'b0);
            for (index = 3; index < 25; index = index + 1)
                ram_m.push(S + (32'd1 << index), 1'b1, 3'd3,
                           {32'h5a5a5a5a, S + (32'd1 << index)}, 1'b0);
            ram_m.push(S, 1'b0, 3'd3, 0, 1'b0);
            for (index = 3; index < 25; index = index + 1)
                ram_m.push(S + (32'd1 << index), 1'b0, 3'd3, 0, 1'b0);
            ram_m.run();
            ram_m.expect_ok(23, {32'h5a5a5a5a, S});
            for (index = 3; index < 25; index = index + 1)
                ram_m.expect_ok(21 + index, {32'h5a5a5a5a, S + (32'd1 << index)});
            $display("PASS: SDRAM byte lanes, wrapped line fill, buffered-line write, banks and rows, address lines, ERROR beyond 32 MiB, refresh (%0d reads, %0d writes, %0d refreshes)",
                     chip.reads, chip.writes, chip.refreshes);
        end
    endtask

    task test_registers;
        integer index;
        begin
            ext_m.clear();
            ext_m.push(32'he8000008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8000004, 1'b0, 3'd2, 0, 1'b0);
            for (index = 0; index < 32; index = index + 1) begin
                ext_m.push(32'he800000c, 1'b1, 3'd2, 32'd1 << index, 1'b0);
                ext_m.push(32'he800000c, 1'b0, 3'd2, 0, 1'b0);
            end
            ext_m.push(32'he8000000, 1'b0, 3'd2, 0, 1'b0); // 66
            ext_m.push(32'he8000008, 1'b1, 3'd2, 32'd1, 1'b0);
            ext_m.push(32'he8000010, 1'b1, 3'd2, 0, 1'b0);
            ext_m.push(32'he9000008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he800000c, 1'b0, 3'd2, 0, 1'b0); // 70
            ext_m.run();
            ext_m.expect_ok(0, 32'h544e3031);
            ext_m.expect_ok(1, 32'd3);
            for (index = 0; index < 32; index = index + 1) begin
                ext_m.expect_write_ok(2 + 2 * index);
                ext_m.expect_ok(3 + 2 * index, 32'd1 << index);
            end
            for (index = 66; index <= 69; index = index + 1)
                ext_m.expect_error(index);
            ext_m.expect_ok(70, 32'h80000000);
            if (dut.cpu_owns !== 1'b0 || tx !== 1'b1)
                $fatal(1, "register accesses moved the UART");
            $display("PASS: EXTS ID, status, scratch walking one and ERROR decode");
        end
    endtask

    // Video, pads, audio and UART share the EXTS port: transfers to each,
    // back to back and after each other's ERROR responses.
    task test_video;
        begin
            ext_m.clear();
            ext_m.push(32'he801000c, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8000008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8010000, 1'b1, 3'd2, 32'd3, 1'b0);
            ext_m.push(32'he8010000, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he800000c, 1'b1, 3'd2, 32'ha5a5a5a5, 1'b0);
            ext_m.push(32'he8011000, 1'b0, 3'd2, 0, 1'b0); // 5
            ext_m.push(32'he800000c, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he9000008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8010000, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8020001, 1'b1, 3'd0, 32'h00007700, 1'b0);
            ext_m.push(32'he8011004, 1'b1, 3'd2, 32'h00123456, 1'b0); // 10
            ext_m.push(32'he803fffe, 1'b1, 3'd1, 32'hbeef0000, 1'b0);
            ext_m.push(32'he8010000, 1'b1, 3'd2, 32'd0, 1'b0);
            ext_m.push(32'he8010000, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8040000, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8000008, 1'b0, 3'd2, 0, 1'b0); // 15
            ext_m.push(32'he8040010, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8040002, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8040004, 1'b1, 3'd2, 32'd200, 1'b0);
            ext_m.push(32'he8040004, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8050000, 1'b0, 3'd2, 0, 1'b0); // 20
            ext_m.push(32'he8000008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he805000c, 1'b1, 3'd2, 32'h11112222, 1'b0);
            ext_m.push(32'he8050008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8050018, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8040000, 1'b0, 3'd2, 0, 1'b0); // 25
            ext_m.push(32'he8050004, 1'b1, 3'd2, 32'd2, 1'b0);
            ext_m.push(32'he8050008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8040008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.run();
            ext_m.expect_ok(0, 32'h544e5631);
            ext_m.expect_ok(1, 32'h544e3031);
            ext_m.expect_write_ok(2);
            ext_m.expect_ok(3, 32'd3);
            ext_m.expect_write_ok(4);
            ext_m.expect_error(5);
            ext_m.expect_ok(6, 32'ha5a5a5a5);
            ext_m.expect_error(7);
            ext_m.expect_ok(8, 32'd3);
            ext_m.expect_error(9);
            ext_m.expect_write_ok(10);
            ext_m.expect_error(11);
            ext_m.expect_write_ok(12);
            ext_m.expect_ok(13, 32'd0);
            ext_m.expect_ok(14, 32'h544e5031);
            ext_m.expect_ok(15, 32'h544e3031);
            ext_m.expect_ok(16, 32'd0);
            ext_m.expect_error(17);
            ext_m.expect_write_ok(18);
            ext_m.expect_ok(19, 32'd200);
            ext_m.expect_ok(20, 32'h544e4131);
            ext_m.expect_ok(21, 32'h544e3031);
            ext_m.expect_write_ok(22);
            ext_m.expect_ok(23, 32'd1);
            ext_m.expect_error(24);
            ext_m.expect_ok(25, 32'h544e5031);
            ext_m.expect_write_ok(26);
            ext_m.expect_ok(27, 32'd0);
            // LINES reads the pins, which the masters may be pulling low,
            // so only its decode and its unused bits are fixed.
            ext_m.expect_write_ok(28);
            if (ext_m.r_data[28][31:8] !== 24'd0)
                $fatal(1, "pad LINES read %x", ext_m.r_data[28]);
            if (dut.sound.frames == 0 || pmod0_dac[0] === 1'bx)
                $fatal(1, "the I2S clocks are not running");
            if ({spk_din, spk_bclk, spk_lrck} !== pmod0_dac[3:1] || spk_on !== 1'b0)
                $fatal(1, "the speaker does not have the stream, or is on");
            repeat (8) @(negedge pix_clk);
            if (dut.screen.palette[1] !== 24'h123456)
                $fatal(1, "palette write through EXTS did not land");
            $display("PASS: EXTS video, pad and audio registers beside the UART registers");
        end
    endtask

    // A video line fetch through the SDRAM's video channel, with the RAM
    // port reading the SDRAM during it: lines 0 and 1 of frame buffer 1 are
    // written through the RAM port, buffer 1 is shown and the raster moved
    // to just before vertical blank, where line 0 is fetched, and then to
    // the end of the frame, where line 1 is fetched as line 0 begins.
    function [63:0] fb_word(input [7:0] y, input [4:0] i);
        integer b;
        begin
            for (b = 0; b < 8; b = b + 1)
                fb_word[8 * b +: 8] = (y * 8'd37) ^ ({i, 3'b000} + b) ^ 8'h5a;
        end
    endfunction

    task automatic expect_line(input [7:0] y);
        integer k;
        reg [63:0] w;
        begin
            for (k = 0; k < 128; k = k + 1) begin
                w = fb_word(y, k / 4);
                if (dut.screen.lb[{y[0], k[6:0]}] !== w[16 * (k % 4) +: 16])
                    $fatal(1, "video line %0d halfword %0d is %h, expected %h", y, k,
                           dut.screen.lb[{y[0], k[6:0]}], w[16 * (k % 4) +: 16]);
            end
        end
    endtask

    task automatic wait_fetch;
        begin
            @(posedge clk);
            while (dut.screen.fd !== dut.screen.fr_req || dut.screen.fetching) @(posedge clk);
        end
    endtask

    // Move the picture by moving the transmitter's raster, which is where the
    // video unit's hcnt and vcnt come from since core-log entry 51: the unit
    // leads the position presented on cx/cy by four, so hcnt 1640 is cx 1636,
    // ten pixels before the line wraps into the next. Call it on a negedge of
    // pix_clk.
    task automatic set_raster(input integer line);
        begin
            dut.hdmi_tx.transmitter.cx = 11'd1636;
            dut.hdmi_tx.transmitter.cy = line;
        end
    endtask

    task test_video_fetch;
        integer y, i;
        begin
            ram_m.clear();
            for (y = 0; y < 2; y = y + 1)
                for (i = 0; i < 32; i = i + 1)
                    ram_m.push(32'h41ff0000 + 256 * y + 8 * i, 1'b1, 3'd3, fb_word(y, i), 1'b0);
            ram_m.push(S + 32'h100, 1'b1, 3'd3, 64'h0f1e2d3c_4b5a6978, 1'b0);
            ram_m.run();
            for (i = 0; i < 65; i = i + 1)
                ram_m.expect_write_ok(i);
            ext_m.clear();
            ext_m.push(32'he8010000, 1'b1, 3'd2, 32'd3, 1'b0);
            ext_m.run();
            ext_m.expect_write_ok(0);
            repeat (8) @(negedge pix_clk);
            set_raster(719);
            // The RAM port's read waits for the line in progress.
            wait (dut.vid_start);
            ram_m.clear();
            ram_m.push(S + 32'h100, 1'b0, 3'd3, 0, 1'b0);
            ram_m.run();
            ram_m.expect_ok(0, 64'h0f1e2d3c_4b5a6978);
            wait_fetch();
            if (dut.screen.vaddr !== 17'h1ff00)
                $fatal(1, "line 0 fetched from %h", dut.screen.vaddr);
            expect_line(0);
            @(negedge pix_clk);
            set_raster(749);
            wait (dut.vid_start);
            wait_fetch();
            if (dut.screen.vaddr !== 17'h1ff01)
                $fatal(1, "line 1 fetched from %h", dut.screen.vaddr);
            expect_line(1);
            expect_line(0);
            repeat (8) @(negedge clk);
            if (dut.screen.late !== 32'd0)
                $fatal(1, "LATE is %0d", dut.screen.late);
            // Stop the fetches before the remaining tests.
            ext_m.clear();
            ext_m.push(32'he8010000, 1'b1, 3'd2, 32'd0, 1'b0);
            ext_m.run();
            ext_m.expect_write_ok(0);
            repeat (8) @(negedge pix_clk);
            set_raster(719);
            repeat (20) @(negedge pix_clk);
            wait_fetch();
            $display("PASS: SDRAM video line fetches beside a RAM port read");
        end
    endtask

    task automatic read_status(input [31:0] expected);
        begin
            ext_m.clear();
            ext_m.push(32'he8000004, 1'b0, 3'd2, 0, 1'b0);
            ext_m.run();
            ext_m.expect_ok(0, expected);
        end
    endtask

    task automatic clear_status(input [31:0] bits);
        begin
            ext_m.clear();
            ext_m.push(32'he8000004, 1'b1, 3'd2, bits, 1'b0);
            ext_m.run();
            ext_m.expect_write_ok(0);
        end
    endtask

    function [7:0] fill_byte(input integer index);
        fill_byte = index * 7 + 3;
    endfunction

    // Read count bytes back to back from the receive register; the first
    // `waiting` of them must be fill_byte(first + n) with bit 8 set, the rest
    // zero.
    task automatic read_rx(input integer first, input integer count,
                           input integer waiting);
        integer index;
        integer batch;
        integer done;
        begin
            done = 0;
            while (done < count) begin
                batch = (count - done > 128) ? 128 : count - done;
                ext_m.clear();
                for (index = 0; index < batch; index = index + 1)
                    ext_m.push(32'he8000010, 1'b0, 3'd2, 0, 1'b0);
                ext_m.run();
                for (index = 0; index < batch; index = index + 1)
                    if (done + index < waiting)
                        ext_m.expect_ok(index, {23'd0, 1'b1, fill_byte(first + done + index)});
                    else
                        ext_m.expect_ok(index, 32'd0);
                done = done + batch;
            end
        end
    endtask

    // Read back to back while one byte arrives: exactly one read returns it,
    // the reads before and after return zero.
    task automatic poll_rx(input [7:0] expected);
        integer index;
        integer seen;
        integer batches;
        begin
            seen = 0;
            for (batches = 0; batches < 3; batches = batches + 1) begin
                ext_m.clear();
                for (index = 0; index < 128; index = index + 1)
                    ext_m.push(32'he8000010, 1'b0, 3'd2, 0, 1'b0);
                ext_m.run();
                for (index = 0; index < 128; index = index + 1)
                    if (ext_m.r_data[index] !== 32'd0) begin
                        if (seen || ext_m.r_data[index] !== {23'd0, 1'b1, expected})
                            $fatal(1, "polled receive read %0d got %x", index,
                                   ext_m.r_data[index]);
                        seen = 1;
                    end
            end
            if (!seen)
                $fatal(1, "polled receive never saw %02x", expected);
        end
    endtask

    task test_uart_rx;
        integer index;
        begin
            read_status(32'h3);
            read_rx(0, 1, 0);
            for (index = 0; index < 3; index = index + 1)
                send_byte(fill_byte(index), 1'b1, BIT_NS);
            #(BIT_NS);
            read_status(32'h7);
            read_rx(0, 4, 3);
            read_status(32'h3);
            $display("PASS: UART receive order, status and empty reads");

            // 3% fast and slow senders, the A25 reading as bytes arrive.
            fork
                begin
                    send_byte(fill_byte(3), 1'b1, BIT_NS * 0.97);
                    send_byte(fill_byte(4), 1'b1, BIT_NS * 1.03);
                    send_byte(fill_byte(5), 1'b1, BIT_NS * 0.97);
                end
                begin
                    #(BIT_NS * 11);
                    read_rx(3, 1, 1);
                end
            join
            #(BIT_NS);
            read_rx(4, 3, 2);
            // At 5% the stop bit is sampled within a few clocks of its edge,
            // so this only passes if the bit times average 37.5 clocks.
            send_byte(8'h55, 1'b1, BIT_NS * 1.05);
            send_byte(8'h2a, 1'b1, BIT_NS * 0.95);
            #(BIT_NS);
            read_status(32'h7);
            ext_m.clear();
            ext_m.push(32'he8000010, 1'b0, 3'd2, 0, 1'b0);
            ext_m.push(32'he8000010, 1'b0, 3'd2, 0, 1'b0);
            ext_m.run();
            ext_m.expect_ok(0, 32'h155);
            ext_m.expect_ok(1, 32'h12a);
            for (index = 6; index < 10; index = index + 1)
                fork
                    send_byte(fill_byte(index), 1'b1, BIT_NS);
                    poll_rx(fill_byte(index));
                join
            $display("PASS: UART receive at +-5%% baud, read while receiving");

            // A low pulse shorter than half a bit is not a start bit.
            rx = 1'b0;
            #(BIT_NS * 0.4);
            rx = 1'b1;
            #(BIT_NS * 12);
            read_status(32'h3);
            send_byte(8'h81, 1'b0, BIT_NS);
            #(BIT_NS);
            read_status(32'h13);
            read_rx(0, 1, 0);
            clear_status(32'h10);
            read_status(32'h3);
            $display("PASS: UART glitch ignored, missing stop bit flagged and cleared");

            for (index = 0; index <= RX_DEPTH; index = index + 1)
                send_byte(fill_byte(index), 1'b1, BIT_NS);
            #(BIT_NS);
            read_status(32'hf);
            read_rx(0, RX_DEPTH + 1, RX_DEPTH);
            clear_status(32'h8);
            read_status(32'h3);
            // The buffer pointers wrapped; it still works.
            send_byte(fill_byte(9), 1'b1, BIT_NS);
            #(BIT_NS);
            read_rx(9, 2, 1);
            if (tx !== 1'b1)
                $fatal(1, "receiving moved the UART transmitter");
            $display("PASS: UART receive buffer holds %0d bytes, flags the next, wraps", RX_DEPTH);
        end
    endtask

    task cpu_transmit(input [8*8-1:0] text, input integer length);
        integer index;
        begin
            ext_m.clear();
            for (index = length - 1; index >= 0; index = index - 1)
                ext_m.push(32'he8000000, 1'b1, 3'd2,
                           {24'hffffff, text[8 * index +: 8]}, 1'b0);
            ext_m.run();
            for (index = 0; index < length; index = index + 1)
                ext_m.expect_write_ok(index);
        end
    endtask

    initial begin
        // The PLL and the AE350 are black boxes here: drive the PLL lock,
        // the bus clock and the AE350's AHB outputs from the masters above.
        force dut.bus_clk = clk;
        force dut.pll_locked = 1'b1;
        force dut.rom_addr = rom_haddr;
        force dut.rom_trans = rom_htrans;
        force dut.ram_addr = ram_haddr;
        force dut.ram_trans = ram_htrans;
        force dut.ram_write = ram_hwrite;
        force dut.ram_size = ram_hsize;
        force dut.ram_burst = 3'b000;
        force dut.ram_prot = ram_prot;
        force dut.ram_wdata = ram_hwdata;
        force dut.exts_addr = ext_haddr;
        force dut.exts_trans = ext_htrans;
        force dut.exts_sel = ext_hsel;
        force dut.exts_write = ext_hwrite;
        force dut.exts_wdata = ext_hwdata;
        force dut.exts_size = ext_hsize;
        force dut.pix_clk = pix_clk;

        wait (dut.resetn);
        wait (dut.sdram.ready);
        repeat (3) @(negedge clk);
        if (TEST == 0) begin
            test_rom();
            test_ram();
            test_sdram();
            test_registers();
            test_video();
            test_uart_rx();
            // The second write waits for the first byte to leave the holding
            // register; the rest wait in turn while the line is sent.
            fork
                cpu_transmit("OK\r\n", 4);
                receive_text("OK\r\n", 4);
            join
            if (dut.cpu_owns !== 1'b1)
                $fatal(1, "a CPU write did not take the UART");
            // After the CPU has the UART, so that NOBOOT stays silent.
            test_video_fetch();
            expect_quiet(3 << NOBOOT_BITS);
            $display("PASS: CPU UART writes are sent in order and NOBOOT stays silent");
        end else begin
            rom_m.clear();
            rom_m.push(32'h80000000, 1'b0, 3'd2, 0, 1'b0);
            rom_m.push(32'h80000004, 1'b0, 3'd2, 0, 1'b1);
            rom_m.push(32'h80000008, 1'b0, 3'd2, 0, 1'b1);
            rom_m.run();
            ram_m.clear();
            ram_m.push(32'h60000000, 1'b1, 3'd2, 64'h1, 1'b0);
            ram_m.push(32'h00000010, 1'b0, 3'd2, 0, 1'b0);
            ram_m.push(32'h60000000, 1'b0, 3'd2, 0, 1'b0);
            ram_m.run();
            ram_m.expect_error(1);
            ext_m.clear();
            ext_m.push(32'he8000008, 1'b0, 3'd2, 0, 1'b0);
            ext_m.run();
            receive_noboot(32'd3, 32'h80000008, 32'd3, 32'd1, 32'h60000000, 32'h82d00001,
                           32'h00000010, 32'h00000010);
            rom_m.clear();
            rom_m.push(32'h80000010, 1'b0, 3'd2, 0, 1'b0);
            rom_m.run();
            receive_noboot(32'd4, 32'h80000010, 32'd3, 32'd1, 32'h60000000, 32'h82d00001,
                           32'h00000010, 32'h00000010);
            fork
                cpu_transmit("Z", 1);
                receive_byte("Z");
            join
            expect_quiet(3 << NOBOOT_BITS);
            $display("PASS: NOBOOT reports the port counts and stray RAM transfers until the CPU writes");
        end
        $finish;
    end

    initial begin
        #100000000;
        $fatal(1, "simulation timed out");
    end
endmodule
