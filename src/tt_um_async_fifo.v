/*
 * Copyright (c) 2024 Your Name
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_async_fifo (
    input  wire [7:0] ui_in,    // Dedicated inputs  : wr_data[7:0]
    output wire [7:0] uo_out,   // Dedicated outputs : rd_data[7:0]
    input  wire [7:0] uio_in,   // Bidir inputs      : [0]=wr_en [1]=rd_en [2]=rd_clk
    output wire [7:0] uio_out,  // Bidir outputs     : [3]=full  [4]=empty
    output wire [7:0] uio_oe,   // Bidir OE          : [4:3]=1 (output), rest=0
    input  wire       ena,      // Always 1 when active -- unused
    input  wire       clk,      // Write domain clock (TT dedicated pin)
    input  wire       rst_n     // Active-low reset (shared both domains)
);

    // Signal extraction
    wire wr_clk = clk;
    wire rd_clk = uio_in[2];
    wire wr_en  = uio_in[0];
    wire rd_en  = uio_in[1];

    wire [7:0] rd_data;
    wire       full, empty;

    // Core async FIFO
    async_fifo #(
        .DATA_WIDTH (8),
        .ADDR_WIDTH (3)    // 2^3 = 8 entries
    ) u_fifo (
        .wr_clk   (wr_clk),
        .wr_rst_n (rst_n),
        .wr_en    (wr_en),
        .wr_data  (ui_in),
        .full     (full),

        .rd_clk   (rd_clk),
        .rd_rst_n (rst_n),
        .rd_en    (rd_en),
        .rd_data  (rd_data),
        .empty    (empty)
    );

    // Output assignments
    assign uo_out     = rd_data;

    assign uio_out[2:0] = 3'b000;
    assign uio_out[3]   = full;
    assign uio_out[4]   = empty;
    assign uio_out[7:5] = 3'b000;

    // [4:3] = output, all others = input
    assign uio_oe = 8'b0001_1000;

    // Suppress unused warning (ena is always 1 in TT -- safe to ignore)
    wire _unused = &{ena, uio_in[7:3], 1'b0};

endmodule
