yosys -import

set top riscv_core
set low_power 1
if {[info exists ::env(LOW_POWER)]} {
    set low_power $::env(LOW_POWER)
}
set liberty ""
if {[info exists ::env(LIBERTY)]} {
    set liberty $::env(LIBERTY)
}
set bpred 0
if {[info exists ::env(BPRED)]} {
    set bpred $::env(BPRED)
}
set tag baseline
if {$low_power != 0} {
    set tag low_power
}
if {$bpred != 0} {
    set tag upgraded
}

set fh [open synthesis/sources.f r]
set files [split [string trim [read $fh]] "\n"]
close $fh

foreach f $files {
    read_verilog -sv -DSYNTHESIS -I rtl $f
}

chparam -set LOW_POWER $low_power $top
chparam -set BPRED $bpred $top
hierarchy -check -top $top
synth -top $top -flatten

if {$liberty ne ""} {
    dfflibmap -liberty $liberty
    abc -liberty $liberty
}

opt_clean -purge
check

file mkdir reports
if {$liberty ne ""} {
    tee -o reports/yosys_stat_$tag.rpt stat -liberty $liberty
} else {
    tee -o reports/yosys_stat_$tag.rpt stat
}
write_verilog -noattr synthesis/riscv_core_$tag.v
