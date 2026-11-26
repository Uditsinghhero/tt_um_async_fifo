`default_nettype none
// =============================================================================
// Module : fifo_mem
// Purpose: Dual-port register-file for async FIFO storage.
//          Write: synchronous on wr_clk.
//          Read : asynchronous (combinational) -- rd_data valid same cycle
//                 as rd_addr update, no read-clock-enable logic needed.
//
//          Depth = 2^ADDR_WIDTH entries.
//          sky130: maps cleanly to DFF array (~64 DFFs for 8x8).
//          No SRAM macro required at this depth.
// =============================================================================
module fifo_mem #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 3    // depth = 2^ADDR_WIDTH = 8
) (
    // Write port (wr_clk domain)
    input  wire                  wr_clk,
    input  wire                  wr_en,
    input  wire [ADDR_WIDTH-1:0] wr_addr,
    input  wire [DATA_WIDTH-1:0] wr_data,

    // Read port (rd_clk domain -- asynchronous)
    input  wire [ADDR_WIDTH-1:0] rd_addr,
    output wire [DATA_WIDTH-1:0] rd_data
);

    localparam DEPTH = (1 << ADDR_WIDTH);  // 8

    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Synchronous write (wr_clk domain)
    always @(posedge wr_clk) begin
        if (wr_en)
            mem[wr_addr] <= wr_data;
    end

    // Asynchronous read (combinational -- safe with Gray-coded rd_addr)
    assign rd_data = mem[rd_addr];

endmodule
`default_nettype wire
