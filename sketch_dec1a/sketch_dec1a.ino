#include <SoftwareSerial.h>

SoftwareSerial fpga(10, 11);  // RX = pino 10 (TX da FPGA); pino 11 nao e ligado

void setup() {
  Serial.begin(115200);       // PC <-> Arduino
  fpga.begin(9600);           // FPGA -> Arduino (mesma taxa do uart_tx)
  Serial.println("Aguardando mensagens da DE10-Lite...");
}

void loop() {
  while (fpga.available()) {
    Serial.write(fpga.read());   // repassa cada byte para o Monitor Serial
  }
}