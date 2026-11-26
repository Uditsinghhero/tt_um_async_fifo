# ==============================================================================
# Timing Constraints -- tt_um_async_fifo
# Tool : OpenSTA (via OpenLane 2 / TinyTapeout CI)
# PDK  : SkyWater 130nm (sky130A)
# ==============================================================================

# -- Write clock (TT dedicated clock pin) -------------------------------------
create_clock -name wr_clk -period 20.000 [get_ports clk]

# -- Read clock (arrives on data pin uio_in[2]) --------------------------------
# Defined here so the timing engine and CDC tools can identify it.
create_clock -name rd_clk -period 40.000 [get_ports {uio_in[2]}]

# -- Asynchronous clock group -------------------------------------------------
# No timing paths between wr_clk and rd_clk should be analyzed by STA.
# The 2-flop ASYNC_REG synchronizers handle metastability; paths through
# them are not checked as normal setup/hold arcs.
set_clock_groups -asynchronous \
    -group [get_clocks wr_clk] \
    -group [get_clocks rd_clk]

# -- False paths across CDC boundary ------------------------------------------
# These cover the two sync_2flop instances (wr_ptr_gray and rd_ptr_gray).
set_false_path -from [get_clocks wr_clk] -to [get_clocks rd_clk]
set_false_path -from [get_clocks rd_clk] -to [get_clocks wr_clk]

# -- I/O delays (conservative TT board estimates) -----------------------------
set_input_delay  -clock wr_clk -max 2.0 [get_ports ui_in]
set_input_delay  -clock wr_clk -max 2.0 [get_ports {uio_in[0]}]
set_input_delay  -clock rd_clk -max 2.0 [get_ports {uio_in[1]}]
set_output_delay -clock rd_clk -max 2.0 [get_ports uo_out]
set_output_delay -clock wr_clk -max 2.0 [get_ports {uio_out[3]}]
set_output_delay -clock rd_clk -max 2.0 [get_ports {uio_out[4]}]
