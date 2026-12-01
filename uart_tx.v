// =============================================================================
// uart_tx.v
// -----------------------------------------------------------------------------
// Bloco 5 do diagrama (parte 1): Transmissor Serial UART.
//
// Formato 8N1: 1 start bit (0), 8 bits de dados (LSB primeiro), 1 stop bit (1).
// Taxa padrao: 9600 bps com clock de 50 MHz -> divisor = 5208
// (erro de taxa = 0,006 %, muito abaixo do limite tolerado de ~2 %).
//
// Interface: quando ocupado = 0, um pulso em 'inicio' captura 'dado' e
// inicia a transmissao. 'ocupado' fica em 1 ate o fim do stop bit.
// =============================================================================
module uart_tx #(
    parameter integer CLK_HZ = 50_000_000,
    parameter integer BAUD   = 9600
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] dado,
    input  wire       inicio,
    output reg        tx,             // linha serial (repouso em 1)
    output reg        ocupado
);

    localparam integer DIV = (CLK_HZ + BAUD / 2) / BAUD;   // ciclos por bit
    localparam integer WD  = (DIV > 1) ? $clog2(DIV) : 1;

    reg [WD-1:0] cnt_baud;
    reg [3:0]    n_bit;               // bits ja transmitidos apos o start bit
    reg [8:0]    shift;               // {stop, dado[7:0]}

    always @(posedge clk) begin
        if (rst) begin
            tx       <= 1'b1;
            ocupado  <= 1'b0;
            cnt_baud <= {WD{1'b0}};
            n_bit    <= 4'd0;
            shift    <= 9'h1FF;
        end else if (!ocupado) begin
            tx <= 1'b1;
            if (inicio) begin
                shift    <= {1'b1, dado};
                tx       <= 1'b0;          // start bit
                ocupado  <= 1'b1;
                cnt_baud <= {WD{1'b0}};
                n_bit    <= 4'd0;
            end
        end else begin
            if (cnt_baud == DIV - 1) begin
                cnt_baud <= {WD{1'b0}};
                if (n_bit == 4'd9) begin
                    ocupado <= 1'b0;       // fim do stop bit
                    tx      <= 1'b1;
                end else begin
                    tx    <= shift[0];     // dados (LSB primeiro) e depois stop
                    shift <= {1'b1, shift[8:1]};
                    n_bit <= n_bit + 4'd1;
                end
            end else begin
                cnt_baud <= cnt_baud + 1'b1;
            end
        end
    end

endmodule
