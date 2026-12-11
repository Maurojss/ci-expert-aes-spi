// minisoc_spi_regbank.sv
// Banco de registradores no dominio clk (sempre ligado).
// Alinhado ao Block Guide MiniSoC AES v1.0.0 (Secao 6).

module minisoc_spi_regbank
    import minisoc_regs_pkg::*;
(
    input  logic         clk,
    input  logic         rst_n,

    // reg-if
    input  logic         req,
    input  logic         we,
    input  logic [5:0]   addr,
    input  logic [31:0]  wdata,
    output logic [31:0]  rdata,
    output logic         rvalid,

    // SYSTEM_CONTROL / SYSTEM_STATUS
    output logic         pll_enable,
    output logic [1:0]   pll_div_sel,
    output logic         mem_sel_aes,
    input  logic         pll_locked,

    // AES_CONTROL e configuracao (capturada pelo engine no START)
    output logic [127:0] aes_key,
    output logic [127:0] aes_iv,
    output logic [63:0]  aes_counter,
    output logic [8:0]   aes_num_blocks,
    output logic [2:0]   aes_mode,
    output logic         aes_decrypt,
    output logic         aes_start,       // pulso de um ciclo de clk

    // AES_STATUS
    input  logic         aes_busy,
    input  logic         aes_done,
    input  logic         aes_error,
    input  logic [8:0]   aes_blocks_done
);

    logic wr;
    assign wr = req && we;

    // ---------------------------------------------------------------
    // Escrita
    // ---------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pll_enable     <= 1'b0;
            pll_div_sel    <= 2'b00;
            mem_sel_aes    <= 1'b0;
            aes_key        <= 128'h0;
            aes_iv         <= 128'h0;
            aes_counter    <= 64'h0;
            aes_num_blocks <= 9'h0;
            aes_mode       <= 3'h0;
            aes_decrypt    <= 1'b0;
            aes_start      <= 1'b0;
        end else begin
            aes_start <= 1'b0;                      // W1P
            if (wr) begin
                case (addr)
                    ADDR_KEY0:       aes_key[127:96]   <= wdata;
                    ADDR_KEY1:       aes_key[95:64]    <= wdata;
                    ADDR_KEY2:       aes_key[63:32]    <= wdata;
                    ADDR_KEY3:       aes_key[31:0]     <= wdata;
                    ADDR_IV0:        aes_iv[127:96]    <= wdata;
                    ADDR_IV1:        aes_iv[95:64]     <= wdata;
                    ADDR_IV2:        aes_iv[63:32]     <= wdata;
                    ADDR_IV3:        aes_iv[31:0]      <= wdata;
                    ADDR_COUNTER_HI: aes_counter[63:32] <= wdata;
                    ADDR_COUNTER_LO: aes_counter[31:0]  <= wdata;
                    ADDR_NUM_BLOCKS: aes_num_blocks    <= wdata[8:0];
                    ADDR_AES_CTRL: begin
                        aes_start   <= wdata[AESCTRL_START];
                        aes_decrypt <= wdata[AESCTRL_DECRYPT];
                        aes_mode    <= wdata[AESCTRL_MODE_LSB +: 3];
                    end
                    ADDR_SYS_CTRL: begin
                        mem_sel_aes <= wdata[SYSCTRL_MEM_SEL];
                        pll_enable  <= wdata[SYSCTRL_PLL_EN];
                        pll_div_sel <= wdata[SYSCTRL_DIV_LSB +: 2];
                    end
                    default: begin end              // RO/reservado: ignorado
                endcase
            end
        end
    end

    // ---------------------------------------------------------------
    // Leitura
    // ---------------------------------------------------------------
    logic [31:0] rd_mux;

    always_comb begin
        rd_mux = 32'h0;
        case (addr)
            ADDR_KEY0:       rd_mux = aes_key[127:96];
            ADDR_KEY1:       rd_mux = aes_key[95:64];
            ADDR_KEY2:       rd_mux = aes_key[63:32];
            ADDR_KEY3:       rd_mux = aes_key[31:0];
            ADDR_IV0:        rd_mux = aes_iv[127:96];
            ADDR_IV1:        rd_mux = aes_iv[95:64];
            ADDR_IV2:        rd_mux = aes_iv[63:32];
            ADDR_IV3:        rd_mux = aes_iv[31:0];
            ADDR_COUNTER_HI: rd_mux = aes_counter[63:32];
            ADDR_COUNTER_LO: rd_mux = aes_counter[31:0];
            ADDR_NUM_BLOCKS: rd_mux = {23'h0, aes_num_blocks};
            ADDR_AES_CTRL: begin
                rd_mux[AESCTRL_DECRYPT]        = aes_decrypt;
                rd_mux[AESCTRL_MODE_LSB +: 3]  = aes_mode;
            end
            ADDR_AES_STATUS: begin
                rd_mux[AESSTAT_BUSY]           = aes_busy;
                rd_mux[AESSTAT_DONE]           = aes_done;
                rd_mux[AESSTAT_ERROR]          = aes_error;
                rd_mux[AESSTAT_BLK_LSB +: 9]   = aes_blocks_done;
            end
            ADDR_VERSION:    rd_mux = VERSION_VALUE;
            ADDR_SYS_CTRL: begin
                rd_mux[SYSCTRL_MEM_SEL]        = mem_sel_aes;
                rd_mux[SYSCTRL_PLL_EN]         = pll_enable;
                rd_mux[SYSCTRL_DIV_LSB +: 2]   = pll_div_sel;
            end
            ADDR_SYS_STATUS: rd_mux[SYSSTAT_PLL_LOCKED] = pll_locked;
            default:         rd_mux = 32'h0;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rdata  <= 32'h0;
            rvalid <= 1'b0;
        end else begin
            rvalid <= req && !we;
            if (req && !we)
                rdata <= rd_mux;
        end
    end

endmodule
