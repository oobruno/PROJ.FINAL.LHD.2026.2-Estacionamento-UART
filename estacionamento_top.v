// =============================================================================
// estacionamento_top.v
// -----------------------------------------------------------------------------
// Controle de Estacionamento Inteligente com Supervisao Serial (UART)
// Unidade Curricular: Sistemas de Descricao de Hardware - IFSC (2026.2)
// Placa alvo: Terasic DE10-Lite (Intel MAX 10 - 10M50DAF484C7G)
//
// Modulo de topo: interliga os cinco blocos funcionais do diagrama de blocos.
//
//   SW[1:0], KEY[1:0] --> [1 Condicionamento] --in/out_pulse, rst, emergencia-->
//   [2 FSM & Contador] --vagas_bin--> [3 Decodificador 7-seg] --> HEX5..HEX0
//                      --status_cancela, lotado--> [4 LEDs] --> LEDR[9:0]
//                      --evento--> [5 Mensagens + UART TX]  --> GPIO[0] (TX)
//
// E/S da placa:
//   SW[0]   sensor da cancela de entrada      LEDR[0] cancela aberta
//   SW[1]   sensor da cancela de saida        LEDR[1] alerta de lotacao
//   KEY[0]  reset sincrono                    LEDR[9] atividade da UART
//   KEY[1]  abertura manual de emergencia     HEX1-0  vagas livres (00-99)
//   UART_TX GPIO[0] (JP1 pino 1)              HEX5-2  "FULL" quando lotado
// =============================================================================
module estacionamento_top #(
    parameter integer CLK_HZ      = 50_000_000,  // clock da placa
    parameter integer BAUD        = 9600,        // taxa da UART
    parameter integer VAGAS_TOTAL = 10,          // capacidade (1 a 99)
    parameter integer DEBOUNCE_MS = 10,          // filtro anti-repique
    parameter integer CANCELA_MS  = 3000,        // tempo de cancela aberta
    parameter integer LED_TX_MS   = 50           // brilho minimo do LED de TX
)(
    input  wire       MAX10_CLK1_50,
    input  wire [1:0] KEY,
    input  wire [1:0] SW,
    output wire [9:0] LEDR,
    output wire [7:0] HEX0,
    output wire [7:0] HEX1,
    output wire [7:0] HEX2,
    output wire [7:0] HEX3,
    output wire [7:0] HEX4,
    output wire [7:0] HEX5,
    output wire       UART_TX
);

    // ------------------------------------------------- constantes derivadas
    localparam integer CICLOS_MS      = CLK_HZ / 1000;
    localparam integer DEB_CICLOS     = (CICLOS_MS * DEBOUNCE_MS > 0) ? CICLOS_MS * DEBOUNCE_MS : 1;
    localparam integer CICLOS_CANCELA = (CICLOS_MS * CANCELA_MS  > 0) ? CICLOS_MS * CANCELA_MS  : 1;
    localparam integer CICLOS_LED_TX  = (CICLOS_MS * LED_TX_MS   > 0) ? CICLOS_MS * LED_TX_MS   : 1;

    wire clk = MAX10_CLK1_50;

    // ------------------------------------------------------- sinais internos
    wire       rst;
    wire       in_pulse, out_pulse, emergencia;
    wire [7:0] vagas_bin;
    wire       status_cancela, lotado;
    wire       evento_valido;
    wire [2:0] evento_codigo;
    wire [1:0] estado_fsm;
    wire [7:0] tx_dado;
    wire       tx_inicio, tx_ocupado;
    wire       fifo_estouro;

    // ---------------------------------------- 1. Condicionamento de entrada
    condicionamento_entrada #(
        .DEB_CICLOS(DEB_CICLOS)
    ) u_condicionamento (
        .clk        (clk),
        .sw         (SW),
        .key_n      (KEY),
        .rst        (rst),
        .in_pulse   (in_pulse),
        .out_pulse  (out_pulse),
        .emergencia (emergencia)
    );

    // ------------------------------------------- 2. FSM & contador de vagas
    fsm_estacionamento #(
        .VAGAS_TOTAL    (VAGAS_TOTAL),
        .CICLOS_CANCELA (CICLOS_CANCELA)
    ) u_fsm (
        .clk            (clk),
        .rst            (rst),
        .in_pulse       (in_pulse),
        .out_pulse      (out_pulse),
        .emergencia     (emergencia),
        .vagas_bin      (vagas_bin),
        .status_cancela (status_cancela),
        .lotado         (lotado),
        .evento_valido  (evento_valido),
        .evento_codigo  (evento_codigo),
        .estado         (estado_fsm)
    );

    // ------------------------------------------- 3. Decodificador 7 segmentos
    decodificador_7seg u_display (
        .vagas_bin (vagas_bin),
        .lotado    (lotado),
        .hex0      (HEX0),
        .hex1      (HEX1),
        .hex2      (HEX2),
        .hex3      (HEX3),
        .hex4      (HEX4),
        .hex5      (HEX5)
    );

    // ---------------------------------------------- 4. Sinalizacao por LEDs
    sinalizacao_leds #(
        .CICLOS_ATIVIDADE (CICLOS_LED_TX)
    ) u_leds (
        .clk            (clk),
        .rst            (rst),
        .status_cancela (status_cancela),
        .lotado         (lotado),
        .uart_ocupada   (tx_ocupado),
        .ledr           (LEDR)
    );

    // ---------------------------------------- 5. Mensagens + transmissor UART
    gerador_mensagens #(
        .VAGAS_TOTAL (VAGAS_TOTAL),
        .FIFO_PROF   (16)            // ate 16 eventos aguardando transmissao
    ) u_mensagens (
        .clk           (clk),
        .rst           (rst),
        .evento_valido (evento_valido),
        .evento_codigo (evento_codigo),
        .vagas_bin     (vagas_bin),
        .tx_dado       (tx_dado),
        .tx_inicio     (tx_inicio),
        .tx_ocupado    (tx_ocupado),
        .fifo_estouro  (fifo_estouro)
    );

    uart_tx #(
        .CLK_HZ (CLK_HZ),
        .BAUD   (BAUD)
    ) u_uart_tx (
        .clk     (clk),
        .rst     (rst),
        .dado    (tx_dado),
        .inicio  (tx_inicio),
        .tx      (UART_TX),
        .ocupado (tx_ocupado)
    );

endmodule
