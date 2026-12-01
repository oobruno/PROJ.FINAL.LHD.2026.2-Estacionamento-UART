// =============================================================================
// tb_uart_tx.v - Testbench do transmissor UART (parametros REAIS da placa)
// -----------------------------------------------------------------------------
// Clock de 50 MHz e 9600 bps. Um receptor independente, baseado apenas em
// TEMPO (amostra no meio de cada bit de 104,17 us), confere cada byte e o
// stop bit, e mede a duracao total do quadro (10 bits = 1,0417 ms).
// =============================================================================
`timescale 1ns/1ps

module tb_uart_tx;

    localparam integer CLK_HZ   = 50_000_000;
    localparam integer BAUD     = 9600;
    localparam real    T_BIT_NS = 1.0e9 / BAUD;                // 104166,67 ns
    localparam integer DIV      = (CLK_HZ + BAUD / 2) / BAUD;  // 5208
    localparam real    T_QUADRO = 10.0 * DIV * 20.0;           // ns (clock de 20 ns)

    reg        clk    = 1'b0;
    reg        rst    = 1'b1;
    reg        inicio = 1'b0;
    reg  [7:0] dado   = 8'h00;
    wire       tx, ocupado;

    integer erros = 0;
    integer k;
    reg  [7:0] recebido;
    reg  [7:0] vetor [0:3];
    real       t_ini, t_fim;

    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) dut (
        .clk(clk), .rst(rst), .dado(dado), .inicio(inicio),
        .tx(tx), .ocupado(ocupado)
    );

    always #10 clk = ~clk;                                     // 50 MHz

    // ----------------------------------------------------- envia um byte
    task enviar;
        input [7:0] b;
        begin
            @(posedge clk);
            while (ocupado) @(posedge clk);
            dado   <= b;
            inicio <= 1'b1;
            @(posedge clk);
            inicio <= 1'b0;
        end
    endtask

    // ------------------------- receptor independente (amostragem por tempo)
    task receber;
        output [7:0] b;
        integer n;
        begin
            @(negedge tx);                                     // start bit
            t_ini = $realtime;
            #(T_BIT_NS / 2.0);
            if (tx !== 1'b0) begin
                $display("  [FALHA] start bit invalido");
                erros = erros + 1;
            end
            for (n = 0; n < 8; n = n + 1) begin
                #(T_BIT_NS);
                b[n] = tx;                                     // LSB primeiro
            end
            #(T_BIT_NS);
            if (tx !== 1'b1) begin
                $display("  [FALHA] stop bit invalido");
                erros = erros + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_uart_tx.vcd");
        $dumpvars(0, tb_uart_tx);

        vetor[0] = 8'h55;      // 0101_0101 (alternado)
        vetor[1] = 8'hA3;
        vetor[2] = "O";
        vetor[3] = "K";

        $display("==========================================================");
        $display(" tb_uart_tx : 50 MHz, %0d bps, divisor = %0d", BAUD, DIV);
        $display("==========================================================");

        repeat (5) @(posedge clk);
        rst <= 1'b0;
        repeat (5) @(posedge clk);

        if (tx !== 1'b1) begin
            $display("  [FALHA] linha TX deve repousar em 1");
            erros = erros + 1;
        end

        for (k = 0; k < 4; k = k + 1) begin
            fork
                enviar(vetor[k]);
                receber(recebido);
            join
            if (recebido === vetor[k])
                $display("  [OK  ] byte 0x%h recebido corretamente", recebido);
            else begin
                $display("  [FALHA] enviado 0x%h, recebido 0x%h", vetor[k], recebido);
                erros = erros + 1;
            end
            @(negedge ocupado);
            t_fim = $realtime;
            if ((t_fim - t_ini) > T_QUADRO - 40.0 && (t_fim - t_ini) < T_QUADRO + 40.0)
                $display("  [OK  ] duracao do quadro = %0.1f us", (t_fim - t_ini) / 1000.0);
            else begin
                $display("  [FALHA] duracao do quadro = %0.1f us (esperado %0.1f us)",
                         (t_fim - t_ini) / 1000.0, T_QUADRO / 1000.0);
                erros = erros + 1;
            end
        end

        $display("----------------------------------------------------------");
        if (erros == 0) $display(" RESULTADO: SUCESSO - nenhum erro");
        else            $display(" RESULTADO: %0d ERRO(S)", erros);
        $display("----------------------------------------------------------");
        $finish;
    end

endmodule
