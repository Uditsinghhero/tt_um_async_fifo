`default_nettype none
// =============================================================================
// Module : async_fifo
// Purpose: Parameterized asynchronous FIFO for Clock Domain Crossing (CDC).
//
// Architecture (Clifford Cummings, SNUG 2002 gold standard):
//
//  wr_clk domain                       rd_clk domain
//  ───────────────────────────────────────────────────────
//   wr_en                               rd_en
//     |                                   |
//   fifo_write_ctrl ─── wr_ptr_gray ──► sync_2flop ──► wptr_sync
//     |                                                    |
//   wr_addr                            rd_addr ◄─── fifo_read_ctrl
//     |                                   |               |
//   fifo_mem ──────────────────────────► rd_data    rd_ptr_gray
//     (async read)                                        |
//                                   rptr_sync ◄── sync_2flop
//     |                                   |
//   full                              empty
//
// Key properties:
//   - Gray code: only 1 bit changes per step -- at most 1 FF goes metastable
//   - 2-flop syncs with ASYNC_REG: no retiming, FFs placed adjacent
//   - Full/empty comparison in Gray domain -- no decode needed
//   - Extra MSB on ADDR_WIDTH+1 bit pointers -- unambiguous full vs empty
//   - Async active-low resets, independent per clock domain
//
// Parameters:
//   DATA_WIDTH : data bus width (default 8)
//   ADDR_WIDTH : log2(depth)   (default 3 -> 8-entry FIFO, fits 1 TT tile)
// =============================================================================
module async_fifo #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 3
) (
    // Write domain
    input  wire                  wr_clk,
    input  wire                  wr_rst_n,
    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] wr_data,
    output wire                  full,

    // Read domain
    input  wire                  rd_clk,
    input  wire                  rd_rst_n,
    input  wire                  rd_en,
    output wire [DATA_WIDTH-1:0] rd_data,
    output wire                  empty
);

    // Internal
    wire [ADDR_WIDTH-1:0] wr_addr,    rd_addr;
    wire [ADDR_WIDTH:0]   wr_ptr_gray, rd_ptr_gray;
    wire [ADDR_WIDTH:0]   wptr_sync,   rptr_sync;

    // -------------------------------------------------------------------------
    // Dual-port memory (8 x 8-bit DFF array)
    // -------------------------------------------------------------------------
    fifo_mem #(
        .DATA_WIDTH (DATA_WIDTH),
        .ADDR_WIDTH (ADDR_WIDTH)
    ) u_mem (
        .wr_clk  (wr_clk),
        .wr_en   (wr_en & ~full),   // Guard: never write when full
        .wr_addr (wr_addr),
        .wr_data (wr_data),
        .rd_addr (rd_addr),
        .rd_data (rd_data)
    );

    // -------------------------------------------------------------------------
    // Write-domain controller
    // -------------------------------------------------------------------------
    fifo_write_ctrl #(.ADDR_WIDTH(ADDR_WIDTH)) u_wctrl (
        .wr_clk     (wr_clk),
        .wr_rst_n   (wr_rst_n),
        .wr_en      (wr_en),
        .rptr_sync  (rptr_sync),     // Synced rd_ptr (Gray) from rd domain
        .wr_addr    (wr_addr),
        .wr_ptr_gray(wr_ptr_gray),   // Crosses to rd domain via sync
        .full       (full)
    );

    // -------------------------------------------------------------------------
    // Read-domain controller
    // -------------------------------------------------------------------------
    fifo_read_ctrl #(.ADDR_WIDTH(ADDR_WIDTH)) u_rctrl (
        .rd_clk     (rd_clk),
        .rd_rst_n   (rd_rst_n),
        .rd_en      (rd_en),
        .wptr_sync  (wptr_sync),     // Synced wr_ptr (Gray) from wr domain
        .rd_addr    (rd_addr),
        .rd_ptr_gray(rd_ptr_gray),   // Crosses to wr domain via sync
        .empty      (empty)
    );

    // -------------------------------------------------------------------------
    // CDC: wr_ptr_gray --> rd_clk domain  (2-flop synchronizer)
    // -------------------------------------------------------------------------
    sync_2flop #(.WIDTH(ADDR_WIDTH+1)) u_sync_wptr (
        .clk   (rd_clk),
        .rst_n (rd_rst_n),
        .d     (wr_ptr_gray),
        .q     (wptr_sync)
    );

    // -------------------------------------------------------------------------
    // CDC: rd_ptr_gray --> wr_clk domain  (2-flop synchronizer)
    // -------------------------------------------------------------------------
    sync_2flop #(.WIDTH(ADDR_WIDTH+1)) u_sync_rptr (
        .clk   (wr_clk),
        .rst_n (wr_rst_n),
        .d     (rd_ptr_gray),
        .q     (rptr_sync)
    );

endmodule
`default_nettype wire
