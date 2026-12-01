// =============================================================================
// tb_fsm_estacionamento.v - Testbench unitario da FSM & Contador de Vagas
// -----------------------------------------------------------------------------
// Capacidade reduzida (3 vagas) e cancela de 20 ciclos para simulacao rapida.
// Todos os eventos emitidos pela FSM sao capturados numa lista e conferidos
// em ordem, junto com o saldo de vagas, o alerta de lotacao e a cancela.
// =============================================================================
`timescale 1ns/1ps

module tb_fsm_estacionamento;

    localparam integer TOTAL   = 3;
    localparam integer CANCELA = 20;

    // codigos de evento (iguais aos da FSM)
    localparam [2:0] EV_INICIO = 3'd0, EV_ENTRADA = 3'd1, EV_SAIDA = 3'd2,
                     EV_LOTADO = 3'd3, EV_NEGADO  = 3'd4, EV_EMERG = 3'd5,
                     EV_ERRO   = 3'd6, EV_LIBERADA = 3'd7;

    localparam [1:0] S_FECHADA = 2'd0, S_ABERTA = 2'd1, S_EMERGENCIA = 2'd2;

    reg        clk = 1'b0, rst = 1'b1;
    reg        in_pulse = 1'b0, out_pulse = 1'b0, emergencia = 1'b0;
    wire [7:0] vagas_bin;
    wire       status_cancela, lotado, evento_valido;
    wire [2:0] evento_codigo;
    wire [1:0] estado;

    fsm_estacionamento #(.VAGAS_TOTAL(TOTAL), .CICLOS_CANCELA(CANCELA)) dut (
        .clk(clk), .rst(rst), .in_pulse(in_pulse), .out_pulse(out_pulse),
        .emergencia(emergencia), .vagas_bin(vagas_bin),
        .status_cancela(status_cancela), .lotado(lotado),
        .evento_valido(evento_valido), .evento_codigo(evento_codigo),
        .estado(estado)
    );

    always #10 clk = ~clk;

    // ---------------------------------------------- captura dos eventos
    reg [2:0] ev_lista [0:63];
    reg [7:0] ev_vagas [0:63];
    integer   n_ev = 0, lidos = 0, erros = 0;

    always @(posedge clk) begin
        if (evento_valido) begin
            ev_lista[n_ev] <= evento_codigo;
            ev_vagas[n_ev] <= vagas_bin;
            n_ev <= n_ev + 1;
        end
    end

    // ----------------------------------------------------------- tarefas
    task pulso_entrada;
        begin
            @(negedge clk) in_pulse = 1'b1;
            @(negedge clk) in_pulse = 1'b0;
            repeat (4) @(negedge clk);
        end
    endtask

    task pulso_saida;
        begin
            @(negedge clk) out_pulse = 1'b1;
            @(negedge clk) out_pulse = 1'b0;
            repeat (4) @(negedge clk);
        end
    endtask

    task verifica;
        input cond;
        input [8*60-1:0] msg;
        begin
            if (cond) $display("  [OK  ] %0s", msg);
            else begin
                $display("  [FALHA] %0s", msg);
                erros = erros + 1;
            end
        end
    endtask

    task espera_evento;                     // confere o proximo evento da lista
        input [2:0] codigo;
        input [7:0] vagas;
        begin
            if (lidos >= n_ev) begin
                $display("  [FALHA] evento %0d esperado, mas nao ocorreu", codigo);
                erros = erros + 1;
            end else if (ev_lista[lidos] !== codigo || ev_vagas[lidos] !== vagas) begin
                $display("  [FALHA] evento #%0d: codigo=%0d vagas=%0d (esperado %0d / %0d)",
                         lidos, ev_lista[lidos], ev_vagas[lidos], codigo, vagas);
                erros = erros + 1;
                lidos = lidos + 1;
            end else begin
                $display("  [OK  ] evento #%0d: codigo=%0d vagas=%0d",
                         lidos, codigo, vagas);
                lidos = lidos + 1;
            end
        end
    endtask

    task cancela_fecha;
        begin
            repeat (CANCELA + 5) @(negedge clk);
        end
    endtask

    // ------------------------------------------------------------ roteiro
    initial begin
        $dumpfile("tb_fsm_estacionamento.vcd");
        $dumpvars(0, tb_fsm_estacionamento);

        $display("==========================================================");
        $display(" tb_fsm_estacionamento : capacidade = %0d vagas", TOTAL);
        $display("==========================================================");

        repeat (3) @(negedge clk);
        rst = 1'b0;
        repeat (3) @(negedge clk);

        $display("-- Reset");
        espera_evento(EV_INICIO, TOTAL);
        verifica(vagas_bin == TOTAL,      "vagas = capacidade apos reset");
        verifica(estado == S_FECHADA,     "cancela FECHADA apos reset");

        $display("-- Entradas ate lotar");
        pulso_entrada;
        verifica(status_cancela == 1'b1,  "cancela abre na entrada");
        espera_evento(EV_ENTRADA, 2);
        pulso_entrada;
        espera_evento(EV_ENTRADA, 1);
        pulso_entrada;
        espera_evento(EV_ENTRADA, 0);
        espera_evento(EV_LOTADO,  0);
        verifica(lotado == 1'b1,          "sinal 'lotado' ativo com 0 vagas");

        $display("-- Temporizacao da cancela");
        verifica(status_cancela == 1'b1,  "cancela ainda aberta");
        cancela_fecha;
        verifica(estado == S_FECHADA,     "cancela fecha apos CICLOS_CANCELA");

        $display("-- Entrada com estacionamento lotado");
        pulso_entrada;
        espera_evento(EV_NEGADO, 0);
        verifica(status_cancela == 1'b0,  "cancela NAO abre quando lotado");
        verifica(vagas_bin == 0,          "contador nao fica negativo");

        $display("-- Saida com estacionamento lotado");
        pulso_saida;
        espera_evento(EV_SAIDA,    1);
        espera_evento(EV_LIBERADA, 1);
        verifica(lotado == 1'b0,          "alerta de lotacao desligado");

        $display("-- Entrada e saida no MESMO ciclo");
        @(negedge clk) begin in_pulse = 1'b1; out_pulse = 1'b1; end
        @(negedge clk) begin in_pulse = 1'b0; out_pulse = 1'b0; end
        repeat (4) @(negedge clk);
        espera_evento(EV_SAIDA,   2);
        espera_evento(EV_ENTRADA, 1);

        $display("-- Abertura de emergencia");
        cancela_fecha;
        @(negedge clk) emergencia = 1'b1;
        repeat (3) @(negedge clk);
        espera_evento(EV_EMERG, 1);
        verifica(estado == S_EMERGENCIA,  "estado EMERGENCIA com botao pressionado");
        repeat (3 * CANCELA) @(negedge clk);
        verifica(status_cancela == 1'b1,  "cancela segue aberta durante emergencia");
        @(negedge clk) emergencia = 1'b0;
        repeat (2) @(negedge clk);
        verifica(estado == S_ABERTA,      "ao soltar: ABERTA (temporizada)");
        cancela_fecha;
        verifica(estado == S_FECHADA,     "e depois FECHADA");

        $display("-- Saidas ate esvaziar + saida incoerente");
        pulso_saida;
        espera_evento(EV_SAIDA, 2);
        pulso_saida;
        espera_evento(EV_SAIDA, 3);
        pulso_saida;
        espera_evento(EV_ERRO,  3);
        verifica(vagas_bin == TOTAL,      "contador nao passa da capacidade");

        $display("-- Reset sincrono");
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        repeat (3) @(negedge clk);
        espera_evento(EV_INICIO, TOTAL);

        verifica(lidos == n_ev,           "nenhum evento extra/inesperado");

        $display("----------------------------------------------------------");
        if (erros == 0) $display(" RESULTADO: SUCESSO - nenhum erro");
        else            $display(" RESULTADO: %0d ERRO(S)", erros);
        $display("----------------------------------------------------------");
        $finish;
    end

endmodule
