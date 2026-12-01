# EstacionamentoUART.sdc - restricoes de tempo
# Clock de 50 MHz da DE10-Lite (MAX10_CLK1_50, PIN_P11)
create_clock -name MAX10_CLK1_50 -period 20.000 [get_ports {MAX10_CLK1_50}]
derive_clock_uncertainty

# Entradas assincronas (chaves e botoes): passam por sincronizador de 2 FF
set_false_path -from [get_ports {KEY[*] SW[*]}]

# Saidas lentas (LEDs, displays e UART a 9600 bps): sem requisito de tempo
set_false_path -to [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*] GPIO[*] DRAM_CS_N DRAM_CKE}]
