read_liberty pdk/sky130hd/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/muqarnas_noc16_sky130_outvalid_sta.v
link_design muqarnas_noc16
read_sdc synthesis/muqarnas_baseline_10ns.sdc

puts "\n===== SETUP PATHS WITH NEGATIVE SLACK ====="
if {[catch {
    report_checks -path_delay max -slack_max 0 -format end
} msg]} {
    puts "SLACK_FILTER_NOT_SUPPORTED: $msg"
    puts "Fallback: report the worst constrained setup path."
    report_checks -path_delay max -format end
}

puts "\n===== WORST CONSTRAINED SETUP PATH ====="
report_checks -path_delay max -format end

puts "\n===== UNCONSTRAINED PATHS ====="
report_checks -unconstrained -path_delay max -format end

puts "\n===== WORST HOLD PATH ====="
report_checks -path_delay min -format end

puts "\n===== END OF CHECK ====="
