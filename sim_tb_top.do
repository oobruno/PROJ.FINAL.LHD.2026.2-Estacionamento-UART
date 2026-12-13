# sim_tb_top.do - simula o sistema completo (tb_estacionamento_top) no ModelSim
# Uso: no ModelSim, File > Change Directory... (pasta do projeto) e depois
#      no console:  do sim_tb_top.do

# Fecha uma simulacao que ainda esteja aberta e limpa a biblioteca
catch {quit -sim}
if {[file exists work]} { vdel -lib work -all }
vlib work

# Compila os modulos do projeto (o Golden Top nao e necessario aqui)
vlog bin2bcd.v
vlog debounce.v
vlog detector_borda.v
vlog condicionamento_entrada.v
vlog fsm_estacionamento.v
vlog decodificador_7seg.v
vlog sinalizacao_leds.v
vlog gerador_mensagens.v
vlog uart_tx.v
vlog estacionamento_top.v

# Compila o testbench
vlog tb_estacionamento_top.v

# Carrega a simulacao
vsim -voptargs=+acc work.tb_estacionamento_top

# Sinais principais na janela de ondas
add wave -divider "Entradas"
add wave sim:/tb_estacionamento_top/clk
add wave sim:/tb_estacionamento_top/KEY
add wave sim:/tb_estacionamento_top/SW
add wave -divider "Saidas"
add wave sim:/tb_estacionamento_top/LEDR
add wave sim:/tb_estacionamento_top/UART_TX
add wave -radix ascii sim:/tb_estacionamento_top/disp_vagas
add wave -radix ascii sim:/tb_estacionamento_top/disp_msg
add wave -divider "FSM"
add wave -radix unsigned sim:/tb_estacionamento_top/dut/u_fsm/vagas_bin
add wave sim:/tb_estacionamento_top/dut/u_fsm/estado
add wave sim:/tb_estacionamento_top/dut/u_fsm/evento_valido
add wave -radix unsigned sim:/tb_estacionamento_top/dut/u_fsm/evento_codigo

# Roda ate o $finish do testbench
run -all
wave zoom full
