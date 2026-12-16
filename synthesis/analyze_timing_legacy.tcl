read_liberty pdk/sky130hd/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/muqarnas_noc16_sky130_sta.v
link_design muqarnas_noc16
read_sdc synthesis/muqarnas_baseline_10ns.sdc

puts "\n========== WORST SETUP PATHS =========="
report_checks -path_delay max -format end

puts "\n========== WORST HOLD PATHS =========="
report_checks -path_delay min -format end

puts "\n========== UNCONSTRAINED PATHS =========="
report_checks -unconstrained -format end

puts "\n========== TIMING REPORT FINISHED =========="
