# sim_tb_uart.do - simula o transmissor UART com os parametros reais (tb_uart_tx)
# 50 MHz e 9600 bps: 4 bytes levam cerca de 4,2 ms de tempo simulado.
# Uso: no ModelSim, File > Change Directory... (pasta do projeto) e depois
#      no console:  do sim_tb_uart.do

# Fecha uma simulacao que ainda esteja aberta e limpa a biblioteca
catch {quit -sim}
if {[file exists work]} { vdel -lib work -all }
vlib work

# So o transmissor e o testbench sao necessarios
vlog uart_tx.v
vlog tb_uart_tx.v

vsim -voptargs=+acc work.tb_uart_tx

add wave -divider "Interface"
add wave sim:/tb_uart_tx/rst
add wave sim:/tb_uart_tx/inicio
add wave -radix hex sim:/tb_uart_tx/dado
add wave sim:/tb_uart_tx/ocupado
add wave -divider "Linha serial"
add wave sim:/tb_uart_tx/tx
add wave -radix hex sim:/tb_uart_tx/recebido
add wave -divider "Interno"
add wave -radix unsigned sim:/tb_uart_tx/dut/n_bit
add wave -radix unsigned sim:/tb_uart_tx/dut/cnt_baud

run -all
wave zoom full
