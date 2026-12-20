# SDC for shared8051 — implementation + signoff (same file, as in the
# LibreLane spm example the two differ only by relaxed max cap/transition).
# Clock: 40 ns = 25 MHz (see config.yaml for why NOT 100 MHz).
# Input/output delay: 8 ns = 20% of the 40 ns period, the LibreLane
# default IO_DELAY_CONSTRAINT. rst/run/host_* are synchronous to clk in
# the testbench (driven on negedge, sampled on posedge), so constraining
# them with the same clock is correct; dbg_*/retire/fault/done are
# registered outputs (retire/fault are regs, done is combinational from
# state+PC — see note in ROADMAP_GDS.md).
#
# This file is written to work both under LibreLane (which sets
# ::env(CLOCK_PERIOD) / ::env(CLOCK_PORT)) and standalone in OpenROAD
# (defaults below apply when the env vars are absent).

if { [info exists ::env(CLOCK_PERIOD)] } {
    set clk_period $::env(CLOCK_PERIOD)
} else {
    set clk_period 40
}
if { [info exists ::env(CLOCK_PORT)] && [llength $::env(CLOCK_PORT)] > 0 } {
    set clk_port [lindex $::env(CLOCK_PORT) 0]
} else {
    set clk_port clk
}

create_clock [get_ports $clk_port] -name $clk_port -period $clk_period
set_clock_uncertainty 1.0 [get_clocks $clk_port]
set_clock_transition 2.0 [get_clocks $clk_port]

# 20% of period for inputs and outputs.
# NOTE (v4 fix): remove_from_collection is a Synopsys DC command and
# is NOT supported by OpenSTA/OpenROAD - it failed at Stage 12.
# List the input ports explicitly instead (clk excluded by construction).
set_input_delay 8.0 -clock [get_clocks $clk_port] [get_ports {rst run host_we host_addr* host_wdata* host_prog_we host_prog_addr* host_prog_data*}]
set_output_delay 8.0 -clock [get_clocks $clk_port] [all_outputs]

set_max_fanout 10 [current_design]
set_load 0.05 [all_outputs]
