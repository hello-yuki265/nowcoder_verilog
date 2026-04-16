vlib work

set sim_args -voptargs=+acc

vlog *.v
vsim $sim_args work.tb_sfifo
add wave -position insertpoint sim:/tb_sfifo/u_sfifo/*

run -all; #100ns