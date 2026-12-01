// =============================================================================
// condicionamento_entrada.v
// -----------------------------------------------------------------------------
// Bloco 1 do diagrama: Condicionamento de Entrada.
//
//  * Gera o reset do sistema: power-on reset + KEY[0] (ativo em baixo),
//    sincronizado ao clock  -> reset SINCRONO para todo o projeto.
//  * Filtra os repiques (debounce) de SW[0], SW[1] e KEY[1].
//  * Detecta as bordas de acionamento dos sensores, gerando pulsos de 1 ciclo.
//
//  Mapeamento:
//    SW[0]  -> sensor de presenca da cancela de ENTRADA  -> in_pulse
//    SW[1]  -> sensor de presenca da cancela de SAIDA    -> out_pulse
//    KEY[0] -> reset sincrono do sistema                 -> rst
//    KEY[1] -> abertura manual de emergencia (nivel)     -> emergencia
// =============================================================================
module condicionamento_entrada #(
    parameter integer DEB_CICLOS = 500_000    // 10 ms @ 50 MHz
)(
    input  wire       clk,
    input  wire [1:0] sw,                     // chaves deslizantes (ativas em alto)
    input  wire [1:0] key_n,                  // botoes da DE10-Lite (ativos em baixo)
    output reg        rst,                    // reset sincrono gerado
    output wire       in_pulse,               // veiculo detectado na entrada
    output wire       out_pulse,              // veiculo detectado na saida
    output wire       emergencia              // KEY[1] pressionado (filtrado)
);

    // -------------------------------------------------------------------------
    // Reset: power-on reset (POR) + KEY[0] sincronizado.
    // Os valores iniciais abaixo sao suportados pelo Quartus (power-up level)
    // e garantem um reset automatico logo apos a configuracao da FPGA.
    // -------------------------------------------------------------------------
    reg [1:0] rst_sync = 2'b11;
    reg [3:0] por_cnt  = 4'd0;
    wire      por_ok   = (por_cnt == 4'hF);

    always @(posedge clk) begin
        rst_sync <= {rst_sync[0], ~key_n[0]};
        if (!por_ok)
            por_cnt <= por_cnt + 1'b1;
        rst <= rst_sync[1] | ~por_ok;
    end

    // -------------------------------------------------------------------------
    // Debounce dos sensores e do botao de emergencia
    // -------------------------------------------------------------------------
    wire sw_in_f, sw_out_f;

    debounce #(.N_CICLOS(DEB_CICLOS)) u_deb_entrada (
        .clk(clk), .rst(rst), .din(sw[0]),     .dout(sw_in_f)
    );

    debounce #(.N_CICLOS(DEB_CICLOS)) u_deb_saida (
        .clk(clk), .rst(rst), .din(sw[1]),     .dout(sw_out_f)
    );

    debounce #(.N_CICLOS(DEB_CICLOS)) u_deb_emergencia (
        .clk(clk), .rst(rst), .din(~key_n[1]), .dout(emergencia)
    );

    // -------------------------------------------------------------------------
    // Deteccao de borda: um pulso por acionamento do sensor
    // -------------------------------------------------------------------------
    detector_borda u_borda_entrada (
        .clk(clk), .rst(rst), .sinal(sw_in_f),  .pulso(in_pulse)
    );

    detector_borda u_borda_saida (
        .clk(clk), .rst(rst), .sinal(sw_out_f), .pulso(out_pulse)
    );

endmodule
