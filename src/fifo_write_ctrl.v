`default_nettype none
// =============================================================================
// Module : fifo_write_ctrl
// Purpose: Write-side controller (wr_clk domain).
//          Maintains binary + Gray write pointer.
//          Generates 'full' using Gray MSB-flip comparison (no binary decode).
//
// Full condition (Clifford Cummings SNUG 2002, Section 5.1):
//   wr_ptr_gray_next == { ~rptr_sync[N:N-1], rptr_sync[N-2:0] }
//   Top 2 bits inverted, lower N-1 bits equal.
//   Catches wrap-around without converting Gray back to binary.
//
// Pointer width = ADDR_WIDTH+1 bits (extra MSB disambiguates full from empty).
// =============================================================================
module fifo_write_ctrl #(
    parameter ADDR_WIDTH = 3
) (
    input  wire                  wr_clk,
    input  wire                  wr_rst_n,
    input  wire                  wr_en,
    // Synchronized read pointer in Gray code (from rd_clk domain via 2-flop)
    input  wire [ADDR_WIDTH:0]   rptr_sync,

    output wire [ADDR_WIDTH-1:0] wr_addr,       // Memory write address (binary)
    output reg  [ADDR_WIDTH:0]   wr_ptr_gray,   // Write pointer (Gray) -- crosses to rd domain
    output reg                   full
);

    reg [ADDR_WIDTH:0] wr_ptr_bin;

    // Next-state wires
    wire [ADDR_WIDTH:0] wr_ptr_bin_next;
    wire [ADDR_WIDTH:0] wr_ptr_gray_next;
    wire                full_next;

    // Increment binary pointer on valid write
    assign wr_ptr_bin_next = wr_ptr_bin + {{ADDR_WIDTH{1'b0}}, (wr_en & ~full)};

    // Binary to Gray: gray = (bin >> 1) ^ bin
    assign wr_ptr_gray_next = (wr_ptr_bin_next >> 1) ^ wr_ptr_bin_next;

    // Full: top 2 MSBs inverted vs synchronized read pointer, rest equal
    assign full_next = (wr_ptr_gray_next ==
                        {~rptr_sync[ADDR_WIDTH:ADDR_WIDTH-1],
                          rptr_sync[ADDR_WIDTH-2:0]});

    // Sequential registers (wr_clk domain)
    always @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_ptr_bin  <= {(ADDR_WIDTH+1){1'b0}};
            wr_ptr_gray <= {(ADDR_WIDTH+1){1'b0}};
            full        <= 1'b0;
        end else begin
            wr_ptr_bin  <= wr_ptr_bin_next;
            wr_ptr_gray <= wr_ptr_gray_next;
            full        <= full_next;
        end
    end

    // Write address is lower ADDR_WIDTH bits of binary pointer
    assign wr_addr = wr_ptr_bin[ADDR_WIDTH-1:0];

endmodule
`default_nettype wire
