// =============================================================================
// decodificador_7seg.v
// -----------------------------------------------------------------------------
// Bloco 3 do diagrama: Decodificador 7-Segmentos.
//
// Converte o saldo binario de vagas (vagas_bin) para BCD e aciona:
//   HEX1 HEX0 : vagas livres, 00 a 99 (com zero a esquerda)
//   HEX5..HEX2: mensagem "FULL" quando o estacionamento esta lotado
//               (apagados no funcionamento normal)
//
// Displays da DE10-Lite: anodo comum -> segmento ACESO com nivel 0.
// Ordem dos bits: HEXn[6:0] = {g, f, e, d, c, b, a}, HEXn[7] = ponto decimal.
// =============================================================================
module decodificador_7seg (
    input  wire [7:0] vagas_bin,
    input  wire       lotado,
    output wire [7:0] hex0,
    output wire [7:0] hex1,
    output wire [7:0] hex2,
    output wire [7:0] hex3,
    output wire [7:0] hex4,
    output wire [7:0] hex5
);

    //                       gfedcba (ativo em baixo)
    localparam [6:0] SEG_APAGADO = 7'b1111111,
                     SEG_TRACO   = 7'b0111111,   // "-"
                     SEG_F       = 7'b0001110,
                     SEG_U       = 7'b1000001,
                     SEG_L       = 7'b1000111;

    function [6:0] digito;
        input [3:0] d;
        begin
            case (d)
                4'd0: digito = 7'b1000000;
                4'd1: digito = 7'b1111001;
                4'd2: digito = 7'b0100100;
                4'd3: digito = 7'b0110000;
                4'd4: digito = 7'b0011001;
                4'd5: digito = 7'b0010010;
                4'd6: digito = 7'b0000010;
                4'd7: digito = 7'b1111000;
                4'd8: digito = 7'b0000000;
                4'd9: digito = 7'b0010000;
                default: digito = SEG_TRACO;
            endcase
        end
    endfunction

    wire [3:0] centena, dezena, unidade;

    bin2bcd u_bcd (
        .bin(vagas_bin), .centena(centena), .dezena(dezena), .unidade(unidade)
    );

    // Fora da faixa 00-99 (nao deve ocorrer) -> exibe "--"
    wire fora_faixa = (centena != 4'd0);

    assign hex0 = {1'b1, fora_faixa ? SEG_TRACO : digito(unidade)};
    assign hex1 = {1'b1, fora_faixa ? SEG_TRACO : digito(dezena)};

    assign hex5 = {1'b1, lotado ? SEG_F : SEG_APAGADO};
    assign hex4 = {1'b1, lotado ? SEG_U : SEG_APAGADO};
    assign hex3 = {1'b1, lotado ? SEG_L : SEG_APAGADO};
    assign hex2 = {1'b1, lotado ? SEG_L : SEG_APAGADO};

endmodule
