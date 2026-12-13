// =============================================================================
// debounce.v
// -----------------------------------------------------------------------------
// Sincronizador de 2 flip-flops + filtro anti-repique (debounce).
//
// A entrada assincrona (chave/botao) passa por dois flip-flops para eliminar
// metaestabilidade. A saida so muda de valor depois que a entrada sincronizada
// permanecer estavel e diferente da saida atual por N_CICLOS ciclos de clock.
// Repiques mais curtos que N_CICLOS sao ignorados.
//
// Projeto : Controle de Estacionamento Inteligente com Supervisao UART
// Placa   : Terasic DE10-Lite (Intel MAX 10 - 10M50DAF484C6GES)
// =============================================================================
module debounce #(
    parameter integer N_CICLOS = 500_000      // 10 ms @ 50 MHz
)(
    input  wire clk,
    input  wire rst,                          // reset sincrono, ativo em alto
    input  wire din,                          // entrada assincrona, ativa em alto
    output reg  dout                          // saida estavel e sincronizada
);

    localparam integer W = (N_CICLOS > 1) ? $clog2(N_CICLOS) : 1;

    reg         sync0, sync1;                 // sincronizador de 2 estagios
    reg [W-1:0] cnt;                          // tempo de estabilidade

    always @(posedge clk) begin
        if (rst) begin
            sync0 <= 1'b0;
            sync1 <= 1'b0;
            cnt   <= {W{1'b0}};
            dout  <= 1'b0;
        end else begin
            sync0 <= din;
            sync1 <= sync0;

            if (sync1 == dout) begin
                cnt <= {W{1'b0}};             // entrada igual a saida: nada a fazer
            end else if (cnt == N_CICLOS - 1) begin
                dout <= sync1;                // estavel por N_CICLOS: aceita
                cnt  <= {W{1'b0}};
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end

endmodule
