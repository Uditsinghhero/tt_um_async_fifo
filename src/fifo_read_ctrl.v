`default_nettype none
// =============================================================================
// Module : fifo_read_ctrl
// Purpose: Read-side controller (rd_clk domain).
//          Maintains binary + Gray read pointer.
//          Generates 'empty' by comparing next Gray read pointer against
//          the synchronized (2-flop) write pointer from the write domain.
//
// Empty condition (Clifford Cummings SNUG 2002, Section 5.2):
//   rd_ptr_gray_next == wptr_sync
//   Both Gray pointers equal -- read has caught up with write.
//
// Pointer width = ADDR_WIDTH+1 bits (extra MSB disambiguates full from empty).
// =============================================================================
module fifo_read_ctrl #(
    parameter ADDR_WIDTH = 3
) (
    input  wire                  rd_clk,
    input  wire                  rd_rst_n,
    input  wire                  rd_en,
    // Synchronized write pointer in Gray code (from wr_clk domain via 2-flop)
    input  wire [ADDR_WIDTH:0]   wptr_sync,

    output wire [ADDR_WIDTH-1:0] rd_addr,       // Memory read address (binary)
    output reg  [ADDR_WIDTH:0]   rd_ptr_gray,   // Read pointer (Gray) -- crosses to wr domain
    output reg                   empty
);

    reg [ADDR_WIDTH:0] rd_ptr_bin;

    // Next-state wires
    wire [ADDR_WIDTH:0] rd_ptr_bin_next;
    wire [ADDR_WIDTH:0] rd_ptr_gray_next;
    wire                empty_next;

    // Increment binary pointer on valid read
    assign rd_ptr_bin_next = rd_ptr_bin + {{ADDR_WIDTH{1'b0}}, (rd_en & ~empty)};

    // Binary to Gray: gray = (bin >> 1) ^ bin
    assign rd_ptr_gray_next = (rd_ptr_bin_next >> 1) ^ rd_ptr_bin_next;

    // Empty: next read pointer Gray equals synchronized write pointer Gray
    assign empty_next = (rd_ptr_gray_next == wptr_sync);

    // Sequential registers (rd_clk domain)
    always @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_ptr_bin  <= {(ADDR_WIDTH+1){1'b0}};
            rd_ptr_gray <= {(ADDR_WIDTH+1){1'b0}};
            empty       <= 1'b1;   // FIFO starts empty
        end else begin
            rd_ptr_bin  <= rd_ptr_bin_next;
            rd_ptr_gray <= rd_ptr_gray_next;
            empty       <= empty_next;
        end
    end

    // Read address is lower ADDR_WIDTH bits of binary pointer
    assign rd_addr = rd_ptr_bin[ADDR_WIDTH-1:0];

endmodule
`default_nettype wire
