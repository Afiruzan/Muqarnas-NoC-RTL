read_liberty pdk/sky130hd/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/muqarnas_noc16_sky130_outvalid_sta.v
link_design muqarnas_noc16
read_sdc synthesis/muqarnas_baseline_10ns.sdc

puts "\n===== CONSTRAINT AUDIT ====="
check_setup -verbose

puts "\n===== WORST SETUP PATH ====="
report_checks -path_delay max -format full

puts "\n===== UNCONSTRAINED PATH CHECK ====="
report_checks -unconstrained -format end

puts "\n===== AUDIT FINISHED ====="
