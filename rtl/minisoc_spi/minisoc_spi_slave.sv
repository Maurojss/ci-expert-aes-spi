// minisoc_spi_slave.sv
// Escravo SPI modo 0 (CPOL=0, CPHA=0), MSB primeiro, no dominio de spi_sclk.
//
// Frame de 40 bits (Block Guide Secao 5.2):
//   {RWb[39], ADDR[38:33], RSV[32], DATA[31:0]}
//   RWb = 0 -> escrita ; RWb = 1 -> leitura ; RSV = 0
//   - mosi e amostrado na borda de subida de spi_sclk;
//   - miso muda na borda de descida.

module minisoc_spi_slave
    import minisoc_regs_pkg::*;
(
    input  logic        rst_n,        // reset global, assincrono, ativo em baixo
    input  logic        spi_sclk,
    input  logic        spi_cs_n,
    input  logic        spi_mosi,
    output logic        spi_miso,

    input  logic [31:0] rd_data,      // dominio clk, estavel entre transacoes

    output logic        req_tgl,      // toggle: um frame valido recebido
    output logic        req_we,       // write enable interno (1 = escrita, i.e. ~RWb)
    output logic [5:0]  req_addr,
    output logic [31:0] req_wdata
);

    logic [38:0] sr;                  // o 40o bit entra direto do pino no commit
    logic [5:0]  bit_cnt;             // 0 a 40

    // ---------------------------------------------------------------
    // Recepcao: zerada por cs_n alto (reinicio de frame)
    // ---------------------------------------------------------------
    always_ff @(posedge spi_sclk or posedge spi_cs_n or negedge rst_n) begin
        if (!rst_n || spi_cs_n) begin
            sr      <= 39'h0;
            bit_cnt <= 6'd0;
        end else if (bit_cnt != 6'(SPI_FRAME_W)) begin
            sr      <= {sr[37:0], spi_mosi};
            bit_cnt <= bit_cnt + 6'd1;
        end
    end

    // ---------------------------------------------------------------
    // Hold e toggle: so rst_n zera. Commit no 40o bit (bit_cnt = 39).
    // No momento do commit (39 bits deslocados em sr):
    //   sr[38]    = RWb (bit 39 do frame; 0 = write, 1 = read)
    //   sr[37:32] = ADDR[5:0] (bits 38:33 do frame)
    //   sr[31]    = RSV (bit 32 do frame, ignorado)
    //   {sr[30:0], spi_mosi} = DATA[31:0]
    // ---------------------------------------------------------------
    always_ff @(posedge spi_sclk or negedge rst_n) begin
        if (!rst_n) begin
            req_tgl   <= 1'b0;
            req_we    <= 1'b0;
            req_addr  <= 6'h0;
            req_wdata <= 32'h0;
        end else if (bit_cnt == 6'(SPI_FRAME_W - 1)) begin   // so chega a 39 com cs_n baixo
            req_we    <= ~sr[38];
            req_addr  <= sr[37:32];
            req_wdata <= {sr[30:0], spi_mosi};
            if (sr[37:32] != ADDR_NOP)
                req_tgl <= ~req_tgl;
        end
    end

    // ---------------------------------------------------------------
    // MISO: carrega rd_data depois do byte de comando (bit_cnt = 8) e desloca a
    // cada borda de descida. Em escrita (RWb = 0), miso fica em 0.
    // ---------------------------------------------------------------
    logic [31:0] miso_sr;
    logic        miso_q;

    always_ff @(negedge spi_sclk or posedge spi_cs_n or negedge rst_n) begin
        if (!rst_n || spi_cs_n) begin
            miso_sr <= 32'h0;
            miso_q  <= 1'b0;
        end else if (bit_cnt == 6'd8) begin
            if (sr[7]) begin                        // RWb = 1 -> frame de leitura
                miso_q  <= rd_data[31];
                miso_sr <= {rd_data[30:0], 1'b0};
            end
        end else if (bit_cnt > 6'd8 && bit_cnt < 6'(SPI_FRAME_W)) begin
            miso_q  <= miso_sr[31];
            miso_sr <= {miso_sr[30:0], 1'b0};
        end
    end

    assign spi_miso = miso_q;

endmodule
