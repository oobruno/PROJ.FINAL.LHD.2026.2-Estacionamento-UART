
# Controle de Estacionamento Inteligente com Supervisão Serial (UART)

Projeto final da unidade curricular **Sistemas de Descrição de Hardware (LDH)** – IFSC, 2026.2.

Sistema digital em Verilog para a placa **Terasic DE10-Lite** (Intel MAX 10 – 10M50DAF484C7G) que controla a cancela de um estacionamento, conta as vagas livres, mostra o saldo nos displays de 7 segmentos e envia um registro de cada evento para um terminal serial via UART.

**Alunos:** Bruno Rossetti e Bruno Ferrari – Engenharia de Controle e Automação, IFSC Câmpus Chapecó

---

## Funcionalidades

- Contagem de vagas livres (capacidade configurável, padrão **10**, máximo 99)
- Cancela temporizada: abre por **3 s** a cada entrada ou saída válida
- Bloqueio de entrada quando o estacionamento está lotado
- Abertura manual de emergência
- Displays: vagas livres em `HEX1-HEX0` e mensagem **`FULL`** em `HEX5-HEX2` quando lotado
- LEDs de sinalização (cancela aberta, lotação, atividade da UART)
- Log de eventos em ASCII pela UART (9600 bps, 8N1), com numeração sequencial

## Mapeamento de E/S na DE10-Lite

| Entrada | Função | Saída | Função |
|---|---|---|---|
| `SW[0]` | Sensor da cancela de entrada | `LEDR[0]` | Cancela aberta |
| `SW[1]` | Sensor da cancela de saída | `LEDR[1]` | Alerta de lotação |
| `KEY[0]` | Reset síncrono | `LEDR[9]` | Atividade da UART |
| `KEY[1]` | Abertura manual de emergência | `HEX1-HEX0` | Vagas livres (00–99) |
| `MAX10_CLK1_50` | Clock de 50 MHz | `HEX5-HEX2` | `FULL` quando lotado |
| | | `GPIO[0]` (JP1, pino 1) | UART TX (GND no pino 12) |

## Diagrama de blocos

```
 SW[1:0], KEY[1:0]
        │
        ▼
 ┌──────────────────────┐  in/out_pulse, rst, emergencia
 │ 1. Condicionamento   │──────────────┐
 │    de entrada        │              ▼
 └──────────────────────┘   ┌──────────────────────┐ vagas_bin  ┌──────────────────────┐
                            │ 2. FSM & Contador    │───────────▶│ 3. Decodificador     │──▶ HEX5..HEX0
                            │    de vagas          │            │    7 segmentos       │
                            └──────────────────────┘            └──────────────────────┘
                               │ status_cancela, lotado   │ evento
                               ▼                          ▼
                    ┌──────────────────────┐   ┌──────────────────────┐
                    │ 4. Sinalização LEDs  │   │ 5. Mensagens + UART  │──▶ GPIO[0] (TX)
                    └──────────────────────┘   └──────────────────────┘
                               │
                               ▼
                           LEDR[9:0]
```

## Máquina de estados (FSM)

Máquina de Moore da cancela, sincronizada com um contador reversível de vagas livres.

| Estado | Descrição |
|---|---|
| `FECHADA` | Cancela abaixada, aguardando veículos |
| `ABERTA` | Cancela levantada por tempo fixo; um novo veículo reinicia a contagem |
| `EMERGENCIA` | Abertura manual (`KEY[1]` pressionado); ao soltar, volta para `ABERTA` |

Regras do contador:

| Situação | Ação | Evento |
|---|---|---|
| Entrada com vagas > 0 | vagas − 1, abre a cancela | `ENTRADA` (e `LOTADO` se chegar a 0) |
| Entrada com vagas = 0 | cancela fica fechada | `NEGADO` |
| Saída com vagas < total | vagas + 1, abre a cancela | `SAIDA` (e `LIBERADA` se saiu de 0) |
| Saída com vagas = total | ignorada (sensor incoerente) | `ERRO` |

Eventos que chegam no mesmo ciclo ficam pendentes e são emitidos nos ciclos seguintes, por prioridade, para que nenhum veículo deixe de ser contado.

## Mensagens na UART

Cada mensagem tem 40 caracteres e termina em CR+LF:

```
[001] SISTEMA INICIADO | LIVRES: 10/10
[002] ENTRADA LIBERADA | LIVRES: 09/10
[012] ALERTA: LOTADO!  | LIVRES: 00/10
```

Eventos possíveis: `SISTEMA INICIADO`, `ENTRADA LIBERADA`, `SAIDA REGISTRADA`, `ALERTA: LOTADO!`, `ENTRADA NEGADA`, `ABERTURA EMERG.`, `ERRO: SEM CARRO`, `VAGA DISPONIVEL`.

Os eventos passam por uma FIFO de 16 posições antes da transmissão, o que evita perda de mensagens quando vários eventos acontecem em sequência rápida.

A DE10-Lite não tem conversor USB-serial integrado (a USB da placa é só o USB-Blaster, usado para gravação). Por isso, a leitura no PC é feita com um **Arduino** como ponte:

| DE10-Lite (JP1) | Arduino |
|---|---|
| Pino 1 – `GPIO[0]` (TX da FPGA) | Pino digital 10 |
| Pino 12 – GND | GND |

Só o fio FPGA → Arduino é ligado: os pinos da FPGA são de 3,3 V e não podem receber os 5 V do Arduino Uno.

```cpp
#include <SoftwareSerial.h>

SoftwareSerial fpga(10, 11);  // RX = pino 10 (TX da FPGA); pino 11 nao e ligado

void setup() {
  Serial.begin(115200);       // Arduino -> PC
  fpga.begin(9600);           // FPGA -> Arduino (8N1)
  Serial.println("Aguardando mensagens da DE10-Lite...");
}

void loop() {
  while (fpga.available()) {
    Serial.write(fpga.read());
  }
}
```

O sketch está em `monitor_uart/monitor_uart.ino`. As mensagens aparecem no Monitor Serial da IDE do Arduino, configurado em 115200 baud.

## Estrutura dos arquivos

| Arquivo | Descrição |
|---|---|
| `DE10_LITE_Golden_Top.v` | Top-level da placa: liga os pinos da DE10-Lite ao projeto |
| `estacionamento_top.v` | Top do projeto: interliga os 5 blocos funcionais |
| `condicionamento_entrada.v` | Bloco 1: reset, debounce e detecção de borda das entradas |
| `debounce.v` | Sincronizador de 2 flip-flops + filtro anti-repique |
| `detector_borda.v` | Gera pulso de 1 ciclo na borda de subida |
| `fsm_estacionamento.v` | Bloco 2: FSM da cancela e contador de vagas |
| `decodificador_7seg.v` | Bloco 3: displays de 7 segmentos (vagas e "FULL") |
| `bin2bcd.v` | Conversor binário → BCD (algoritmo Double Dabble) |
| `sinalizacao_leds.v` | Bloco 4: LEDs de sinalização |
| `gerador_mensagens.v` | Bloco 5: FIFO de eventos e montagem das mensagens ASCII |
| `uart_tx.v` | Bloco 5: transmissor UART 8N1 |
| `tb_fsm_estacionamento.v` | Testbench da FSM e do contador |
| `tb_uart_tx.v` | Testbench do transmissor UART |
| `tb_estacionamento_top.v` | Testbench do sistema completo |
| `sim_tb_*.do` | Scripts de simulação para o ModelSim |
| `EstacionamentoUART.qpf` / `.qsf` | Projeto e configurações do Quartus (pinagem) |
| `EstacionamentoUART.sdc` | Restrições de tempo (clock de 50 MHz) |

## Parâmetros

Definidos em `estacionamento_top.v` e ajustados na instância do `DE10_LITE_Golden_Top.v`:

| Parâmetro | Padrão | Descrição |
|---|---|---|
| `CLK_HZ` | 50 000 000 | Frequência do clock |
| `BAUD` | 9600 | Taxa da UART |
| `VAGAS_TOTAL` | 10 | Capacidade do estacionamento (1 a 99) |
| `DEBOUNCE_MS` | 10 | Tempo do filtro anti-repique |
| `CANCELA_MS` | 3000 | Tempo de cancela aberta |
| `LED_TX_MS` | 50 | Tempo mínimo aceso do LED de TX |

## Como compilar e gravar

1. Abra `EstacionamentoUART.qpf` no **Quartus Prime Lite 18.1**
2. *Processing → Start Compilation*
3. *Tools → Programmer*, selecione o `output_files/EstacionamentoUART.sof` e grave na DE10-Lite

## Como simular (ModelSim)

No ModelSim, use *File → Change Directory* para a pasta do projeto e rode no console:

```tcl
do sim_tb_fsm.do    # FSM e contador de vagas
do sim_tb_uart.do   # transmissor UART (50 MHz, 9600 bps)
do sim_tb_top.do    # sistema completo
```

O testbench do sistema completo mostra no final `RESULTADO: SUCESSO` quando todas as verificações passam.

## Teste na placa

Trecho do log recebido no Monitor Serial durante o teste na DE10-Lite:

```
[012] ENTRADA LIBERADA | LIVRES: 04/10
...
[016] ENTRADA LIBERADA | LIVRES: 00/10
[017] ALERTA: LOTADO!  | LIVRES: 00/10
[018] SAIDA REGISTRADA | LIVRES: 01/10
[019] VAGA DISPONIVEL  | LIVRES: 01/10
...
[035] SAIDA REGISTRADA | LIVRES: 10/10
[036] ERRO: SEM CARRO  | LIVRES: 10/10
...
[050] ENTRADA LIBERADA | LIVRES: 00/10
[051] ALERTA: LOTADO!  | LIVRES: 00/10
[052] ENTRADA NEGADA   | LIVRES: 00/10
[057] ABERTURA EMERG.  | LIVRES: 00/10
[001] SISTEMA INICIADO | LIVRES: 10/10   <- após reset (KEY[0])
```

Todos os tipos de evento foram observados. A numeração seguiu sem saltos (nenhuma mensagem perdida) e o saldo de vagas ficou coerente em todas as linhas.

## Resultados de síntese

Quartus Prime Lite 18.1, MAX 10:

| Recurso | Uso |
|---|---|
| Elementos lógicos | 585 / 49 760 (1 %) |
| Registradores | 247 |
| Bits de memória | 176 |
| Fmax (Slow 85 °C) | 145,62 MHz (requisito: 50 MHz) |
