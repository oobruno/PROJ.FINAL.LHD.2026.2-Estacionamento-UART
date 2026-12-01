// =============================================================================
// fsm_estacionamento.v
// -----------------------------------------------------------------------------
// Bloco 2 do diagrama: FSM & Contador de Vagas.
//
// Maquina de estados da cancela (Moore) sincronizada com um contador
// reversivel de vagas livres.
//
//   Estados da cancela:
//     FECHADA    : cancela abaixada, aguardando veiculos.
//     ABERTA     : cancela levantada por CICLOS_CANCELA ciclos (temporizada).
//                  Um novo veiculo durante a abertura reinicia o tempo.
//     EMERGENCIA : abertura manual (KEY[1] pressionado). Ao soltar o botao a
//                  cancela volta para ABERTA e fecha apos o tempo normal.
//
//   Regras do contador (vagas livres, de VAGAS_TOTAL ate 0):
//     Entrada com vagas > 0          -> vagas - 1, abre cancela, evento ENTRADA
//                                       (se chegar a 0 -> evento LOTADO)
//     Entrada com vagas = 0          -> BLOQUEADA, cancela fechada, evento NEGADO
//     Saida   com vagas < TOTAL      -> vagas + 1, abre cancela, evento SAIDA
//                                       (se saiu de 0   -> evento LIBERADA)
//     Saida   com vagas = TOTAL      -> ignorada (sensor incoerente), evento ERRO
//
//   Eventos: a cada evento operacional e gerado um pulso evento_valido com o
//   codigo correspondente, consumido pelo gerador de mensagens UART. Eventos
//   que chegam no mesmo ciclo ficam "pendentes" e sao emitidos nos ciclos
//   seguintes, em ordem de prioridade -> nenhum veiculo deixa de ser contado.
// =============================================================================
module fsm_estacionamento #(
    parameter integer VAGAS_TOTAL    = 10,           // capacidade (1 a 99)
    parameter integer CICLOS_CANCELA = 150_000_000   // 3 s @ 50 MHz
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       in_pulse,          // pulso: veiculo no sensor de entrada
    input  wire       out_pulse,         // pulso: veiculo no sensor de saida
    input  wire       emergencia,        // nivel: botao de emergencia pressionado

    output reg  [7:0] vagas_bin,         // saldo atual de vagas livres
    output wire       status_cancela,    // 1 = cancela aberta
    output wire       lotado,            // 1 = zero vagas livres
    output reg        evento_valido,     // pulso de 1 ciclo
    output reg  [2:0] evento_codigo,     // codigo do evento (ver localparams)
    output reg  [1:0] estado             // estado atual (depuracao)
);

    // ---------------------------------------------------------------- estados
    localparam [1:0] S_FECHADA    = 2'd0,
                     S_ABERTA     = 2'd1,
                     S_EMERGENCIA = 2'd2;

    // ------------------------------------------------------- codigos de evento
    localparam [2:0] EV_INICIO   = 3'd0,
                     EV_ENTRADA  = 3'd1,
                     EV_SAIDA    = 3'd2,
                     EV_LOTADO   = 3'd3,
                     EV_NEGADO   = 3'd4,
                     EV_EMERG    = 3'd5,
                     EV_ERRO     = 3'd6,
                     EV_LIBERADA = 3'd7;

    localparam integer TW = (CICLOS_CANCELA > 1) ? $clog2(CICLOS_CANCELA) : 1;
    localparam [7:0]   TOTAL = VAGAS_TOTAL;

    reg [TW-1:0] timer;

    // Eventos pendentes (aguardando a vez de serem atendidos)
    reg pend_inicio, pend_emerg, pend_lotado, pend_liberada, pend_in, pend_out;
    reg emerg_d;

    wire emerg_sobe = emergencia & ~emerg_d;
    wire ev_emerg   = emerg_sobe | pend_emerg;
    wire ev_in      = in_pulse   | pend_in;
    wire ev_out     = out_pulse  | pend_out;

    // ---------------------------------------------------------------------
    // Arbitro de eventos (combinacional): escolhe UM evento por ciclo.
    // Prioridade: INICIO > EMERG > LOTADO > LIBERADA > SAIDA > ENTRADA
    // (a saida tem prioridade sobre a entrada para liberar vaga antes)
    // ---------------------------------------------------------------------
    reg srv_inicio, srv_emerg, srv_lotado, srv_liberada, srv_out, srv_in;

    always @* begin
        srv_inicio   = 1'b0;
        srv_emerg    = 1'b0;
        srv_lotado   = 1'b0;
        srv_liberada = 1'b0;
        srv_out      = 1'b0;
        srv_in       = 1'b0;
        if      (pend_inicio)   srv_inicio   = 1'b1;
        else if (ev_emerg)      srv_emerg    = 1'b1;
        else if (pend_lotado)   srv_lotado   = 1'b1;
        else if (pend_liberada) srv_liberada = 1'b1;
        else if (ev_out)        srv_out      = 1'b1;
        else if (ev_in)         srv_in       = 1'b1;
    end

    wire entrada_ok = srv_in  && (vagas_bin != 8'd0);
    wire saida_ok   = srv_out && (vagas_bin <  TOTAL);
    wire abrir      = entrada_ok | saida_ok;

    assign lotado         = (vagas_bin == 8'd0);
    assign status_cancela = (estado != S_FECHADA);

    // ---------------------------------------------------------------------
    // Registradores: contador, eventos e estado da cancela
    // ---------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            vagas_bin     <= TOTAL;
            estado        <= S_FECHADA;
            timer         <= {TW{1'b0}};
            evento_valido <= 1'b0;
            evento_codigo <= EV_INICIO;
            pend_inicio   <= 1'b1;           // anuncia o (re)inicio do sistema
            pend_emerg    <= 1'b0;
            pend_lotado   <= 1'b0;
            pend_liberada <= 1'b0;
            pend_in       <= 1'b0;
            pend_out      <= 1'b0;
            emerg_d       <= 1'b0;
        end else begin
            emerg_d       <= emergencia;
            evento_valido <= 1'b0;

            // Por padrao todo evento nao atendido continua pendente
            pend_emerg <= ev_emerg & ~srv_emerg;
            pend_in    <= ev_in    & ~srv_in;
            pend_out   <= ev_out   & ~srv_out;

            // ---------------- atendimento do evento escolhido -------------
            if (srv_inicio) begin
                pend_inicio   <= 1'b0;
                evento_valido <= 1'b1;
                evento_codigo <= EV_INICIO;
            end

            if (srv_emerg) begin
                evento_valido <= 1'b1;
                evento_codigo <= EV_EMERG;
            end

            if (srv_lotado) begin
                pend_lotado   <= 1'b0;
                evento_valido <= 1'b1;
                evento_codigo <= EV_LOTADO;
            end

            if (srv_liberada) begin
                pend_liberada <= 1'b0;
                evento_valido <= 1'b1;
                evento_codigo <= EV_LIBERADA;
            end

            if (srv_out) begin
                evento_valido <= 1'b1;
                if (saida_ok) begin
                    vagas_bin     <= vagas_bin + 8'd1;
                    evento_codigo <= EV_SAIDA;
                    if (vagas_bin == 8'd0)
                        pend_liberada <= 1'b1;    // estacionamento deixou de estar lotado
                end else begin
                    evento_codigo <= EV_ERRO;     // saida sem veiculo no patio
                end
            end

            if (srv_in) begin
                evento_valido <= 1'b1;
                if (entrada_ok) begin
                    vagas_bin     <= vagas_bin - 8'd1;
                    evento_codigo <= EV_ENTRADA;
                    if (vagas_bin == 8'd1)
                        pend_lotado <= 1'b1;      // ultima vaga ocupada
                end else begin
                    evento_codigo <= EV_NEGADO;   // lotado: entrada bloqueada
                end
            end

            // ---------------- FSM da cancela ------------------------------
            case (estado)
                S_FECHADA: begin
                    if (emergencia) begin
                        estado <= S_EMERGENCIA;
                    end else if (abrir) begin
                        estado <= S_ABERTA;
                        timer  <= {TW{1'b0}};
                    end
                end

                S_ABERTA: begin
                    if (emergencia) begin
                        estado <= S_EMERGENCIA;
                    end else if (abrir) begin
                        timer  <= {TW{1'b0}};     // novo veiculo: reinicia o tempo
                    end else if (timer == CICLOS_CANCELA - 1) begin
                        estado <= S_FECHADA;
                    end else begin
                        timer  <= timer + 1'b1;
                    end
                end

                S_EMERGENCIA: begin
                    if (!emergencia) begin
                        estado <= S_ABERTA;
                        timer  <= {TW{1'b0}};
                    end
                end

                default: estado <= S_FECHADA;
            endcase
        end
    end

endmodule
