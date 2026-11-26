`default_nettype none
// =============================================================================
// Module : sync_2flop
// Purpose: 2-stage flip-flop synchronizer for safe Clock Domain Crossing (CDC).
//          ASYNC_REG attribute prevents synthesis/P&R from optimizing or
//          retiming this metastability chain, and places both FFs adjacent.
//
// Ref    : Clifford Cummings, SNUG 2002
// =============================================================================
module sync_2flop #(
    parameter WIDTH = 4
) (
    input  wire             clk,    // Destination domain clock
    input  wire             rst_n,  // Active-low async reset
    input  wire [WIDTH-1:0] d,      // Data from source domain
    output wire [WIDTH-1:0] q       // Synchronized output
);

    // ASYNC_REG: Critical -- do NOT remove.
    // 1) Prevents Yosys / OpenLane from merging, retiming, or optimizing these FFs
    // 2) Instructs P&R to co-locate sync1 and sync2 (minimize inter-stage skew)
    (* ASYNC_REG = "TRUE" *) reg [WIDTH-1:0] sync1;
    (* ASYNC_REG = "TRUE" *) reg [WIDTH-1:0] sync2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync1 <= {WIDTH{1'b0}};
            sync2 <= {WIDTH{1'b0}};
        end else begin
            sync1 <= d;       // Stage 1: may go metastable
            sync2 <= sync1;   // Stage 2: resolves within one full clk period
        end
    end

    assign q = sync2;

endmodule
`default_nettype wire
