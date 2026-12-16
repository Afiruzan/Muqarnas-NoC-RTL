read_liberty pdk/sky130hd/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/muqarnas_noc16_sky130_outvalid_sta.v
link_design muqarnas_noc16
read_sdc synthesis/sweep_8.0ns.sdc
report_checks -path_delay max -format end
