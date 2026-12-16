read_liberty pdk/sky130hd/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/muqarnas_noc16_sky130_mapped.v
link_design muqarnas_noc16
read_sdc synthesis/muqarnas_baseline_10ns.sdc

puts "\n========== TIMING UNITS =========="
report_units

puts "\n========== WORST SETUP PATHS =========="
report_checks -path_delay max -format full_clock_expanded -group_path_count 10

puts "\n========== WORST HOLD PATHS =========="
report_checks -path_delay min -format full_clock_expanded -group_path_count 10

puts "\n========== UNCONSTRAINED PATHS =========="
report_checks -unconstrained -group_path_count 5

puts "\n========== DESIGN CHECKS =========="
report_check_types -violators -max_slew -max_capacitance -max_fanout
