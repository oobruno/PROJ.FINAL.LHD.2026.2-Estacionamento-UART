// =============================================================================
// sinalizacao_leds.v
// -----------------------------------------------------------------------------
// Bloco 4 do diagrama: Sinalizacao Visual Local.
//
//   LEDR[0] : cancela ABERTA (aceso) / FECHADA (apagado)
//   LEDR[1] : alerta de lotacao maxima (zero vagas livres)
//   LEDR[9] : atividade da UART (pulso alongado para ficar visivel)
//   LEDR[8:2]: nao utilizados (apagados)
// =============================================================================
module sinalizacao_leds #(
    parameter integer CICLOS_ATIVIDADE = 2_500_000   // 50 ms @ 50 MHz
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       status_cancela,
    input  wire       lotado,
    input  wire       uart_ocupada,
    output wire [9:0] ledr
);

    localparam integer W = (CICLOS_ATIVIDADE > 1) ? $clog2(CICLOS_ATIVIDADE + 1) : 1;

    // Alongador de pulso: mantem o LED de atividade aceso por um tempo minimo
    reg [W-1:0] cnt_atividade;

    always @(posedge clk) begin
        if (rst)
            cnt_atividade <= {W{1'b0}};
        else if (uart_ocupada)
            cnt_atividade <= CICLOS_ATIVIDADE;
        else if (cnt_atividade != {W{1'b0}})
            cnt_atividade <= cnt_atividade - 1'b1;
    end

    wire led_atividade = (cnt_atividade != {W{1'b0}});

    assign ledr = {led_atividade, 7'b0000000, lotado, status_cancela};

endmodule
