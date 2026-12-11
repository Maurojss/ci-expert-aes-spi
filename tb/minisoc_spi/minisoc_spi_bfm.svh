// minisoc_spi_bfm.svh
// Mestre SPI (modo 0, MSB primeiro) para os testbenches da Semana 5.
// Alinhado ao Block Guide v1.0.0 Secao 5.2:
//   Frame 40 bits = {RWb[39], ADDR[38:33], RSV[32], DATA[31:0]}
//   RWb = 0 -> WRITE ; RWb = 1 -> READ ; RSV = 0

task automatic spi_xfer(input logic [47:0] tx, input int nbits, output logic [47:0] rx);
    rx = 48'h0;
    spi_cs_n = 1'b0;
    #(SCLK_HALF_NS);
    for (int i = nbits - 1; i >= 0; i--) begin
        spi_mosi = tx[i];
        #(SCLK_HALF_NS);
        rx = {rx[46:0], spi_miso};
        spi_sclk = 1'b1;
        #(SCLK_HALF_NS);
        spi_sclk = 1'b0;
    end
    #(SCLK_HALF_NS);
    spi_cs_n = 1'b1;
    spi_mosi = 1'b0;
    #(2 * SCLK_HALF_NS);
endtask

// Escrita: um frame de 40 bits {RWb=0, addr[5:0], RSV=0, data[31:0]}
task automatic spi_write32(input logic [5:0] a, input logic [31:0] d);
    logic [47:0] rx;
    spi_xfer({8'h00, 1'b0, a, 1'b0, d}, 40, rx);
endtask

// Leitura em duas transacoes: frame 1 pede `a` (RWb=1); frame 2 (ADDR_NOP) devolve o dado
task automatic spi_read32(input logic [5:0] a, output logic [31:0] d);
    logic [47:0] rx1, rx2;
    spi_xfer({8'h00, 1'b1, a, 1'b0, 32'h0}, 40, rx1);
    spi_xfer({8'h00, 1'b1, ADDR_NOP, 1'b0, 32'h0}, 40, rx2);
    d = rx2[31:0];
endtask
