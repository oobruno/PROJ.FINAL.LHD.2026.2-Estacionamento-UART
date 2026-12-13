// =============================================================================
// gerador_mensagens.v
// -----------------------------------------------------------------------------
// Bloco 5 do diagrama (parte 2): formatador das mensagens ASCII enviadas ao
// terminal de supervisao pela UART.
//
// Cada evento da FSM e armazenado numa FIFO (codigo + saldo de vagas no
// instante do evento). As mensagens sao montadas caractere a caractere e
// entregues ao uart_tx. Formato (40 caracteres, terminado em CR+LF):
//
//      [001] SISTEMA INICIADO | LIVRES: 10/10
//      [002] ENTRADA LIBERADA | LIVRES: 09/10
//      [012] ALERTA: LOTADO!  | LIVRES: 00/10
//
//   [NNN]  -> numero sequencial do registro (000 a 999, BCD)
//   LIVRES -> vagas livres / capacidade total
// =============================================================================
module gerador_mensagens #(
    parameter integer VAGAS_TOTAL = 10,
    parameter integer FIFO_PROF   = 8       // profundidade da FIFO (potencia de 2)
)(
    input  wire       clk,
    input  wire       rst,
    // eventos vindos da FSM
    input  wire       evento_valido,
    input  wire [2:0] evento_codigo,
    input  wire [7:0] vagas_bin,
    // interface com o uart_tx
    output reg  [7:0] tx_dado,
    output reg        tx_inicio,
    input  wire       tx_ocupado,
    // status
    output reg        fifo_estouro         // sticky: algum evento foi perdido
);

    localparam integer LEN = 40;                       // caracteres por mensagem
    localparam integer AW  = $clog2(FIFO_PROF);

    localparam [7:0] TOT_D = 8'h30 + (VAGAS_TOTAL / 10);
    localparam [7:0] TOT_U = 8'h30 + (VAGAS_TOTAL % 10);

    // Rotulos de 16 caracteres (um por codigo de evento)
    localparam [16*8-1:0] R_INICIO   = "SISTEMA INICIADO",
                          R_ENTRADA  = "ENTRADA LIBERADA",
                          R_SAIDA    = "SAIDA REGISTRADA",
                          R_LOTADO   = "ALERTA: LOTADO! ",
                          R_NEGADO   = "ENTRADA NEGADA  ",
                          R_EMERG    = "ABERTURA EMERG. ",
                          R_ERRO     = "ERRO: SEM CARRO ",
                          R_LIBERADA = "VAGA DISPONIVEL ";

    localparam [11*8-1:0] SUFIXO     = " | LIVRES: ";

    // ------------------------------------------------------------------ FIFO
    reg [10:0]   fifo_mem [0:FIFO_PROF-1];          // {codigo[2:0], vagas[7:0]}
    reg [AW-1:0] wr_ptr, rd_ptr;
    reg [AW:0]   ocupacao;

    wire fifo_vazia = (ocupacao == 0);
    wire fifo_cheia = (ocupacao == FIFO_PROF);

    // ------------------------------------------------- maquina de transmissao
    localparam [1:0] M_OCIOSO  = 2'd0,
                     M_CARREGA = 2'd1,
                     M_DISPARO = 2'd2,
                     M_ESPERA  = 2'd3;

    reg [1:0] m_estado;
    reg [5:0] idx;                     // caractere atual (0 .. LEN-1)
    reg [2:0] msg_codigo;
    reg [7:0] msg_vagas;
    reg [3:0] seq_c, seq_d, seq_u;     // numero do registro em BCD

    wire pop  = (m_estado == M_OCIOSO) && !fifo_vazia;
    wire push = evento_valido && !fifo_cheia;

    // Saldo de vagas da mensagem em BCD
    wire [3:0] v_c, v_d, v_u;
    bin2bcd u_bcd (.bin(msg_vagas), .centena(v_c), .dezena(v_d), .unidade(v_u));

    // ------------------------------------------- caractere na posicao 'i'
    function [7:0] caractere;
        input [5:0] i;
        input [2:0] cod;
        input [3:0] vd, vu, sc, sd, su;
        reg [16*8-1:0] rotulo;
        begin
            case (cod)
                3'd0:    rotulo = R_INICIO;
                3'd1:    rotulo = R_ENTRADA;
                3'd2:    rotulo = R_SAIDA;
                3'd3:    rotulo = R_LOTADO;
                3'd4:    rotulo = R_NEGADO;
                3'd5:    rotulo = R_EMERG;
                3'd6:    rotulo = R_ERRO;
                default: rotulo = R_LIBERADA;
            endcase

            if (i == 6'd0)       caractere = "[";
            else if (i == 6'd1)  caractere = 8'h30 + sc;
            else if (i == 6'd2)  caractere = 8'h30 + sd;
            else if (i == 6'd3)  caractere = 8'h30 + su;
            else if (i == 6'd4)  caractere = "]";
            else if (i == 6'd5)  caractere = " ";
            else if (i <= 6'd21) caractere = rotulo[(21 - i) * 8 +: 8];
            else if (i <= 6'd32) caractere = SUFIXO[(32 - i) * 8 +: 8];
            else if (i == 6'd33) caractere = 8'h30 + vd;
            else if (i == 6'd34) caractere = 8'h30 + vu;
            else if (i == 6'd35) caractere = "/";
            else if (i == 6'd36) caractere = TOT_D;
            else if (i == 6'd37) caractere = TOT_U;
            else if (i == 6'd38) caractere = 8'h0D;      // CR
            else                 caractere = 8'h0A;      // LF
        end
    endfunction

    // ------------------------------------------------------------ FIFO (RTL)
    always @(posedge clk) begin
        if (rst) begin
            wr_ptr       <= {AW{1'b0}};
            rd_ptr       <= {AW{1'b0}};
            ocupacao     <= {(AW+1){1'b0}};
            fifo_estouro <= 1'b0;
        end else begin
            if (push) begin
                fifo_mem[wr_ptr] <= {evento_codigo, vagas_bin};
                wr_ptr           <= wr_ptr + 1'b1;
            end
            if (evento_valido && fifo_cheia)
                fifo_estouro <= 1'b1;
            if (pop)
                rd_ptr <= rd_ptr + 1'b1;

            case ({push, pop})
                2'b10:   ocupacao <= ocupacao + 1'b1;
                2'b01:   ocupacao <= ocupacao - 1'b1;
                default: ocupacao <= ocupacao;
            endcase
        end
    end

    // ------------------------------------------------ montagem e envio
    always @(posedge clk) begin
        if (rst) begin
            m_estado   <= M_OCIOSO;
            idx        <= 6'd0;
            msg_codigo <= 3'd0;
            msg_vagas  <= 8'd0;
            tx_dado    <= 8'h00;
            tx_inicio  <= 1'b0;
            seq_c      <= 4'd0;
            seq_d      <= 4'd0;
            seq_u      <= 4'd0;
        end else begin
            tx_inicio <= 1'b0;

            case (m_estado)
                M_OCIOSO: begin
                    if (pop) begin
                        {msg_codigo, msg_vagas} <= fifo_mem[rd_ptr];
                        idx      <= 6'd0;
                        m_estado <= M_CARREGA;
                        // incrementa o numero do registro (BCD 000..999)
                        if (seq_u != 4'd9) begin
                            seq_u <= seq_u + 4'd1;
                        end else begin
                            seq_u <= 4'd0;
                            if (seq_d != 4'd9) begin
                                seq_d <= seq_d + 4'd1;
                            end else begin
                                seq_d <= 4'd0;
                                seq_c <= (seq_c == 4'd9) ? 4'd0 : seq_c + 4'd1;
                            end
                        end
                    end
                end

                M_CARREGA: begin
                    if (!tx_ocupado) begin
                        tx_dado   <= caractere(idx, msg_codigo, v_d, v_u,
                                               seq_c, seq_d, seq_u);
                        tx_inicio <= 1'b1;
                        m_estado  <= M_DISPARO;
                    end
                end

                M_DISPARO: begin
                    m_estado <= M_ESPERA;          // uart_tx registra 'ocupado'
                end

                M_ESPERA: begin
                    if (!tx_ocupado) begin
                        if (idx == LEN - 1) begin
                            m_estado <= M_OCIOSO;  // mensagem completa
                        end else begin
                            idx      <= idx + 6'd1;
                            m_estado <= M_CARREGA;
                        end
                    end
                end
            endcase
        end
    end

endmodule
