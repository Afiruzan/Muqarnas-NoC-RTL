read_liberty pdk/sky130hd/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/muqarnas_noc16_sky130_route_decode_sta.v
link_design muqarnas_noc16
read_sdc synthesis/muqarnas_baseline_10ns.sdc

puts "\n===== ROUTE-DECODE SETUP PATH ====="
report_checks -path_delay max -format end

puts "\n===== ROUTE-DECODE HOLD PATH ====="
report_checks -path_delay min -format end

puts "\n===== ANALYSIS FINISHED ====="
