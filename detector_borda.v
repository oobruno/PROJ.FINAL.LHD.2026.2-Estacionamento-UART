// =============================================================================
// detector_borda.v
// -----------------------------------------------------------------------------
// Detector de borda de subida: gera um pulso de exatamente 1 ciclo de clock
// quando o sinal de entrada (ja sincronizado) passa de 0 para 1.
// =============================================================================
module detector_borda (
    input  wire clk,
    input  wire rst,
    input  wire sinal,
    output wire pulso
);

    reg sinal_d;

    always @(posedge clk) begin
        if (rst) sinal_d <= 1'b0;
        else     sinal_d <= sinal;
    end

    assign pulso = sinal & ~sinal_d;

endmodule
