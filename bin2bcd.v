// =============================================================================
// bin2bcd.v
// -----------------------------------------------------------------------------
// Conversor binario (8 bits) -> BCD (3 digitos) pelo algoritmo
// "Double Dabble" (shift-and-add-3). Totalmente combinacional.
// =============================================================================
module bin2bcd (
    input  wire [7:0] bin,
    output reg  [3:0] centena,
    output reg  [3:0] dezena,
    output reg  [3:0] unidade
);

    integer    i;
    reg [19:0] s;          // [19:16]=centena [15:12]=dezena [11:8]=unidade [7:0]=bin

    always @* begin
        s       = 20'd0;
        s[7:0]  = bin;
        for (i = 0; i < 8; i = i + 1) begin
            if (s[11:8]  >= 4'd5) s[11:8]  = s[11:8]  + 4'd3;
            if (s[15:12] >= 4'd5) s[15:12] = s[15:12] + 4'd3;
            if (s[19:16] >= 4'd5) s[19:16] = s[19:16] + 4'd3;
            s = s << 1;
        end
        centena = s[19:16];
        dezena  = s[15:12];
        unidade = s[11:8];
    end

endmodule
