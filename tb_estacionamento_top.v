// =============================================================================
// tb_estacionamento_top.v - Testbench do SISTEMA COMPLETO
// -----------------------------------------------------------------------------
// Aciona SW/KEY como um operador, recebe a linha UART_TX com um receptor
// serial 8N1 (como o terminal do PC) e confere as mensagens ASCII, o display
// de 7 segmentos e os LEDs.
//
// Para a simulacao ser rapida, o clock e "declarado" como 153600 Hz:
//     divisor UART = 153600 / 9600 = 16 ciclos por bit (mesma logica do real)
//     debounce = 1 ms = 153 ciclos | cancela = 20 ms = 3060 ciclos
// =============================================================================
`timescale 1ns/1ps

module tb_estacionamento_top;

    localparam integer CLK_HZ  = 153_600;
    localparam integer BAUD    = 9600;
    localparam integer DIV     = (CLK_HZ + BAUD / 2) / BAUD;   // 16
    localparam integer DEB     = (CLK_HZ / 1000) * 1;          // 153
    localparam integer CANCELA = (CLK_HZ / 1000) * 20;         // 3060
    localparam integer TOTAL   = 10;

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b11;          // botoes soltos (ativos em baixo)
    reg  [1:0] SW  = 2'b00;
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire       UART_TX;

    estacionamento_top #(
        .CLK_HZ(CLK_HZ), .BAUD(BAUD), .VAGAS_TOTAL(TOTAL),
        .DEBOUNCE_MS(1), .CANCELA_MS(20), .LED_TX_MS(1)
    ) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3),
        .HEX4(HEX4), .HEX5(HEX5), .UART_TX(UART_TX)
    );

    always #10 clk = ~clk;

    integer erros = 0, n_checks = 0;

    // =========================================================================
    // Receptor UART 8N1 (modelo do terminal serial)
    // =========================================================================
    localparam [1:0] RX_OCIOSO = 2'd0, RX_START = 2'd1, RX_DADOS = 2'd2, RX_STOP = 2'd3;

    reg  [1:0]       rx_estado = RX_OCIOSO;
    integer          rx_cnt = 0, rx_n = 0;
    reg  [7:0]       rx_byte;
    reg  [8*64-1:0]  rx_linha = 0;
    reg  [8*64-1:0]  rx_msgs [0:127];
    integer          n_msgs = 0, erros_quadro = 0, ocioso = 0;

    always @(posedge clk) begin
        // contador de linha ociosa (usado para esperar o fim das mensagens)
        if (UART_TX === 1'b1 && rx_estado == RX_OCIOSO) ocioso <= ocioso + 1;
        else                                            ocioso <= 0;

        case (rx_estado)
            RX_OCIOSO: if (UART_TX === 1'b0) begin
                           rx_estado <= RX_START;
                           rx_cnt    <= DIV / 2 - 1;
                       end
            RX_START:  if (rx_cnt == 0) begin
                           rx_cnt <= DIV - 1;
                           if (UART_TX === 1'b0) begin
                               rx_estado <= RX_DADOS;
                               rx_n      <= 0;
                           end else
                               rx_estado <= RX_OCIOSO;
                       end else rx_cnt <= rx_cnt - 1;
            RX_DADOS:  if (rx_cnt == 0) begin
                           rx_cnt         <= DIV - 1;
                           rx_byte[rx_n]  <= UART_TX;
                           rx_n           <= rx_n + 1;
                           if (rx_n == 7) rx_estado <= RX_STOP;
                       end else rx_cnt <= rx_cnt - 1;
            RX_STOP:   if (rx_cnt == 0) begin
                           rx_estado <= RX_OCIOSO;
                           if (UART_TX !== 1'b1) erros_quadro <= erros_quadro + 1;
                           if (rx_byte == 8'h0A) begin            // LF: fim da linha
                               rx_msgs[n_msgs] <= rx_linha;
                               n_msgs          <= n_msgs + 1;
                               $display("      terminal> %0s", rx_linha);
                               rx_linha        <= 0;
                           end else if (rx_byte != 8'h0D) begin   // ignora CR
                               rx_linha <= {rx_linha[8*63-1:0], rx_byte};
                           end
                       end else rx_cnt <= rx_cnt - 1;
        endcase
    end

    // =========================================================================
    // Decodificacao dos displays (ativo em baixo) para caractere ASCII
    // =========================================================================
    function [7:0] seg2ascii;
        input [6:0] s;
        begin
            case (s)
                7'h40: seg2ascii = "0";  7'h79: seg2ascii = "1";
                7'h24: seg2ascii = "2";  7'h30: seg2ascii = "3";
                7'h19: seg2ascii = "4";  7'h12: seg2ascii = "5";
                7'h02: seg2ascii = "6";  7'h78: seg2ascii = "7";
                7'h00: seg2ascii = "8";  7'h10: seg2ascii = "9";
                7'h0E: seg2ascii = "F";  7'h41: seg2ascii = "U";
                7'h47: seg2ascii = "L";  7'h7F: seg2ascii = " ";
                7'h3F: seg2ascii = "-";
                default: seg2ascii = "?";
            endcase
        end
    endfunction

    wire [15:0] disp_vagas = {seg2ascii(HEX1[6:0]), seg2ascii(HEX0[6:0])};
    wire [31:0] disp_msg   = {seg2ascii(HEX5[6:0]), seg2ascii(HEX4[6:0]),
                              seg2ascii(HEX3[6:0]), seg2ascii(HEX2[6:0])};

    // =========================================================================
    // Tarefas auxiliares
    // =========================================================================
    function [7:0] dig;                       // 0..9 -> ASCII
        input integer v;
        dig = 8'h30 + v;
    endfunction

    // monta a mensagem esperada: "[NNN] ROTULO........ | LIVRES: VV/10"
    function [8*64-1:0] msg_esperada;
        input integer    seq;
        input [16*8-1:0] rotulo;
        input integer    vagas;
        begin
            msg_esperada = {dig(seq / 100), dig((seq / 10) % 10), dig(seq % 10)};
            msg_esperada = {"[", msg_esperada[23:0], "] ", rotulo, " | LIVRES: ",
                            dig(vagas / 10), dig(vagas % 10), "/",
                            dig(TOTAL / 10), dig(TOTAL % 10)};
        end
    endfunction

    task verifica;
        input            cond;
        input [8*60-1:0] msg;
        begin
            n_checks = n_checks + 1;
            if (cond) $display("  [OK  ] %0s", msg);
            else begin
                $display("  [FALHA] %0s", msg);
                erros = erros + 1;
            end
        end
    endtask

    integer lidas = 0;                        // mensagens ja conferidas

    task confere_msg;                         // confere a proxima mensagem
        input integer    seq;
        input [16*8-1:0] rotulo;
        input integer    vagas;
        reg   [8*64-1:0] esp;
        begin
            esp = msg_esperada(seq, rotulo, vagas);
            n_checks = n_checks + 1;
            if (lidas >= n_msgs) begin
                $display("  [FALHA] mensagem nao recebida: %0s", esp);
                erros = erros + 1;
            end else if (rx_msgs[lidas] !== esp) begin
                $display("  [FALHA] recebida: %0s", rx_msgs[lidas]);
                $display("          esperada: %0s", esp);
                erros = erros + 1;
                lidas = lidas + 1;
            end else begin
                $display("  [OK  ] UART: %0s", esp);
                lidas = lidas + 1;
            end
        end
    endtask

    task espera_uart;                         // espera a linha serial ociosa
        begin
            repeat (2 * DIV) @(posedge clk);
            while (ocioso < 30 * DIV) @(posedge clk);
        end
    endtask

    task aciona_sensor;                       // liga e desliga uma chave SW
        input integer bit_sw;
        begin
            SW[bit_sw] = 1'b1;  repeat (DEB + 20) @(posedge clk);
            SW[bit_sw] = 1'b0;  repeat (DEB + 20) @(posedge clk);
        end
    endtask

    task sensor_com_repique;                  // chave com ruido mecanico
        input integer bit_sw;
        integer r;
        begin
            for (r = 0; r < 6; r = r + 1) begin
                SW[bit_sw] = 1'b1; repeat (DEB / 6) @(posedge clk);
                SW[bit_sw] = 1'b0; repeat (DEB / 8) @(posedge clk);
            end
            SW[bit_sw] = 1'b1; repeat (DEB + 20) @(posedge clk);
            for (r = 0; r < 6; r = r + 1) begin
                SW[bit_sw] = 1'b0; repeat (DEB / 6) @(posedge clk);
                SW[bit_sw] = 1'b1; repeat (DEB / 8) @(posedge clk);
            end
            SW[bit_sw] = 1'b0; repeat (DEB + 20) @(posedge clk);
        end
    endtask

    // =========================================================================
    // Roteiro de teste
    // =========================================================================
    integer seq, k;

    initial begin
        $dumpfile("tb_estacionamento_top.vcd");
        $dumpvars(0, tb_estacionamento_top);

        $display("====================================================================");
        $display(" tb_estacionamento_top : sistema completo (capacidade %0d vagas)", TOTAL);
        $display("====================================================================");
        seq = 0;

        // ---------------------------------------------------------------- 1
        $display("\n### 1. Power-on reset e mensagem de inicio");
        repeat (50) @(posedge clk);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "SISTEMA INICIADO", 10);
        verifica(disp_vagas == "10",  "HEX1-HEX0 = 10");
        verifica(LEDR[1:0] == 2'b00,  "LEDR[1:0] = 00 (fechada, nao lotado)");

        // ---------------------------------------------------------------- 2
        $display("\n### 2. Entrada de veiculo");
        SW[0] = 1'b1; repeat (DEB + 20) @(posedge clk);
        verifica(LEDR[0] == 1'b1,     "LEDR[0] = 1 (cancela aberta)");
        SW[0] = 1'b0; repeat (DEB + 20) @(posedge clk);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "ENTRADA LIBERADA", 9);
        verifica(disp_vagas == "09",  "HEX1-HEX0 = 09");

        // ---------------------------------------------------------------- 3
        $display("\n### 3. Fechamento automatico da cancela");
        repeat (CANCELA + 100) @(posedge clk);
        verifica(LEDR[0] == 1'b0,     "cancela fechou apos CANCELA_MS");

        // ---------------------------------------------------------------- 4
        $display("\n### 4. Debounce: chave com repiques conta uma unica vez");
        sensor_com_repique(0);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "ENTRADA LIBERADA", 8);
        verifica(disp_vagas == "08",  "HEX1-HEX0 = 08");

        // ---------------------------------------------------------------- 5
        $display("\n### 5. Ocupacao total e alerta de lotacao");
        for (k = 0; k < 8; k = k + 1) aciona_sensor(0);
        espera_uart;
        for (k = 0; k < 8; k = k + 1) begin
            seq = seq + 1; confere_msg(seq, "ENTRADA LIBERADA", 7 - k);
        end
        seq = seq + 1; confere_msg(seq, "ALERTA: LOTADO! ", 0);
        verifica(disp_vagas == "00",  "HEX1-HEX0 = 00");
        verifica(LEDR[1] == 1'b1,     "LEDR[1] = 1 (lotado)");
        verifica(disp_msg == "FULL",  "HEX5-HEX2 = FULL");

        // ---------------------------------------------------------------- 6
        $display("\n### 6. Entrada bloqueada (lotado)");
        repeat (CANCELA + 100) @(posedge clk);
        SW[0] = 1'b1; repeat (DEB + 20) @(posedge clk);
        verifica(LEDR[0] == 1'b0,     "cancela permanece fechada");
        SW[0] = 1'b0; repeat (DEB + 20) @(posedge clk);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "ENTRADA NEGADA  ", 0);
        verifica(disp_vagas == "00",  "contador nao fica negativo");

        // ---------------------------------------------------------------- 7
        $display("\n### 7. Saida com estacionamento lotado");
        aciona_sensor(1);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "SAIDA REGISTRADA", 1);
        seq = seq + 1; confere_msg(seq, "VAGA DISPONIVEL ", 1);
        verifica(LEDR[1] == 1'b0,     "LEDR[1] = 0");
        verifica(disp_msg == "    ",  "HEX5-HEX2 apagados");

        // ---------------------------------------------------------------- 8
        $display("\n### 8. Abertura manual de emergencia (KEY[1])");
        repeat (CANCELA + 100) @(posedge clk);
        KEY[1] = 1'b0; repeat (DEB + 20) @(posedge clk);
        verifica(LEDR[0] == 1'b1,     "cancela abre com KEY[1]");
        repeat (2 * CANCELA) @(posedge clk);
        verifica(LEDR[0] == 1'b1,     "continua aberta com KEY[1] pressionado");
        KEY[1] = 1'b1; repeat (DEB + 20) @(posedge clk);
        repeat (CANCELA + 100) @(posedge clk);
        verifica(LEDR[0] == 1'b0,     "fecha apos soltar + tempo da cancela");
        espera_uart;
        seq = seq + 1; confere_msg(seq, "ABERTURA EMERG. ", 1);

        // ---------------------------------------------------------------- 9
        $display("\n### 9. Esvaziar e saida incoerente");
        for (k = 0; k < 10; k = k + 1) aciona_sensor(1);
        espera_uart;
        for (k = 0; k < 9; k = k + 1) begin
            seq = seq + 1; confere_msg(seq, "SAIDA REGISTRADA", 2 + k);
        end
        seq = seq + 1; confere_msg(seq, "ERRO: SEM CARRO ", 10);
        verifica(disp_vagas == "10",  "contador nao passa da capacidade");
        verifica(dut.u_mensagens.fifo_estouro == 1'b0, "rajada de 10 eventos sem estouro da FIFO");

        // --------------------------------------------------------------- 10
        $display("\n### 10. Entrada e saida no mesmo ciclo");
        aciona_sensor(0);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "ENTRADA LIBERADA", 9);
        SW = 2'b11; repeat (DEB + 20) @(posedge clk);
        SW = 2'b00; repeat (DEB + 20) @(posedge clk);
        espera_uart;
        seq = seq + 1; confere_msg(seq, "SAIDA REGISTRADA", 10);
        seq = seq + 1; confere_msg(seq, "ENTRADA LIBERADA", 9);

        // --------------------------------------------------------------- 11
        $display("\n### 11. Reset sincrono pelo KEY[0]");
        KEY[0] = 1'b0; repeat (20) @(posedge clk);
        KEY[0] = 1'b1; repeat (20) @(posedge clk);
        espera_uart;
        confere_msg(1, "SISTEMA INICIADO", 10);
        verifica(disp_vagas == "10",  "contador volta para a capacidade");
        verifica(erros_quadro == 0,   "nenhum erro de quadro na UART");

        $display("\n====================================================================");
        if (erros == 0) $display(" RESULTADO: SUCESSO - %0d verificacoes, nenhum erro", n_checks);
        else            $display(" RESULTADO: %0d ERRO(S) em %0d verificacoes", erros, n_checks);
        $display("====================================================================");
        $finish;
    end

endmodule
