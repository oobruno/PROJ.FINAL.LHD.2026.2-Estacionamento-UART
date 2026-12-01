# sim_tb_fsm.do - simula a FSM e o contador de vagas (tb_fsm_estacionamento)
# Uso: no ModelSim, File > Change Directory... (pasta do projeto) e depois
#      no console:  do sim_tb_fsm.do

# Fecha uma simulacao que ainda esteja aberta e limpa a biblioteca
catch {quit -sim}
if {[file exists work]} { vdel -lib work -all }
vlib work

# So a FSM e o testbench sao necessarios
vlog fsm_estacionamento.v
vlog tb_fsm_estacionamento.v

vsim -voptargs=+acc work.tb_fsm_estacionamento

add wave -divider "Entradas"
add wave sim:/tb_fsm_estacionamento/clk
add wave sim:/tb_fsm_estacionamento/rst
add wave sim:/tb_fsm_estacionamento/in_pulse
add wave sim:/tb_fsm_estacionamento/out_pulse
add wave sim:/tb_fsm_estacionamento/emergencia
add wave -divider "FSM"
add wave -radix unsigned sim:/tb_fsm_estacionamento/vagas_bin
add wave -radix unsigned sim:/tb_fsm_estacionamento/estado
add wave sim:/tb_fsm_estacionamento/status_cancela
add wave sim:/tb_fsm_estacionamento/lotado
add wave -divider "Eventos"
add wave sim:/tb_fsm_estacionamento/evento_valido
add wave -radix unsigned sim:/tb_fsm_estacionamento/evento_codigo
add wave -radix unsigned sim:/tb_fsm_estacionamento/dut/timer

run -all
wave zoom full
