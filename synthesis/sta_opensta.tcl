set tag baseline
if {[info exists ::env(TAG)]} {
    set tag $::env(TAG)
}
read_liberty $::env(LIBERTY)
read_verilog synthesis/riscv_core_$tag.v
link_design riscv_core
read_sdc constraints/riscv_core.sdc
report_checks -path_delay max -group_path_count 5 -format full_clock_expanded > reports/sta_setup_$tag.rpt
report_checks -path_delay min -group_path_count 3 > reports/sta_hold_$tag.rpt
report_clock_min_period > reports/sta_min_period_$tag.rpt
report_design_area > reports/sta_area_$tag.rpt
report_power > reports/sta_power_$tag.rpt
exit
