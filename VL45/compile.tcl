vlib work

set sim_args -voptargs=+acc

vlog *.v
vlog *.sv

vsim $sim_args work.tb_asyn_fifo

run -all; #100ns