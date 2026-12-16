# Exploratory signoff constraints: 10 ns clock
create_clock -name clk -period 10.000 [get_ports clk]
set_clock_uncertainty 0.200 [get_clocks clk]

# Explicitly constrain all top-level data/control inputs.
# rst_n is assigned a delay for coverage checking, then excluded
# from ordinary timing paths because it is an asynchronous reset.
set_input_delay -max 1.000 -clock clk \
  [get_ports {rst_n tx_valid* tx_flit* rx_ready* cfg_in* cfg_we}]

set_input_delay -min 0.000 -clock clk \
  [get_ports {rst_n tx_valid* tx_flit* rx_ready* cfg_in* cfg_we}]

set_false_path -from [get_ports rst_n]

# Constrain all top-level outputs.
set_output_delay -max 1.000 -clock clk [all_outputs]
set_output_delay -min 0.000 -clock clk [all_outputs]
