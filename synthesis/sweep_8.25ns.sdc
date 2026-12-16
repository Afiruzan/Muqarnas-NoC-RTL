# TEMPLATE ONLY — not used by generic Yosys synthesis.
# Exploratory target: 10 ns clock period (100 MHz). Replace with the actual design target.
# Input/output delays below are assumed example budgets, not measured board-level values.
create_clock -name clk -period 8.25 [get_ports clk]
set_clock_uncertainty 0.200 [get_clocks clk]
set_input_delay 1.000 -clock clk [get_ports {rst_n tx_valid* tx_flit* rx_ready* cfg_in* cfg_we}]
set_output_delay 1.000 -clock clk [get_ports {tx_ready* rx_valid* rx_flit* cfg_reject cfg_pending cfg_active* err_cnt* ovf_any unf_any conflict_cycle* occ_total* noc_empty}]
set_false_path -from [get_ports rst_n]
