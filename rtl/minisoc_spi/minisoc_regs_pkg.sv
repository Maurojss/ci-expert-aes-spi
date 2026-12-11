// minisoc_regs_pkg.sv
// Constantes do front-end SPI e do banco de registradores (Semana 5).
// Alinhado ao Block Guide MiniSoC AES v1.0.0 (Secoes 4.1, 5, 6 e 8.2).

package minisoc_regs_pkg;

    // ------------------------------------------------------------------
    // Frame SPI (modo 0, MSB primeiro):
    //   {RWb[39], ADDR[38:33], RSV[32], DATA[31:0]} = 40 bits
    //   RWb = 0 -> WRITE ; RWb = 1 -> READ request ; RSV = 0
    // ------------------------------------------------------------------
    localparam int          SPI_FRAME_W = 40;
    localparam int          SPI_ADDR_W  = 6;
    localparam logic [5:0]  ADDR_NOP    = 6'h3F;   // fase de retorno da leitura

    // ------------------------------------------------------------------
    // Enderecos (palavras de 32 bits, Block Guide Secao 6)
    // ------------------------------------------------------------------
    localparam logic [5:0] ADDR_KEY0        = 6'h00;  // RW  cfg_key[127:96]
    localparam logic [5:0] ADDR_KEY1        = 6'h01;  // RW  cfg_key[95:64]
    localparam logic [5:0] ADDR_KEY2        = 6'h02;  // RW  cfg_key[63:32]
    localparam logic [5:0] ADDR_KEY3        = 6'h03;  // RW  cfg_key[31:0]
    localparam logic [5:0] ADDR_IV0         = 6'h04;  // RW  cfg_iv[127:96]
    localparam logic [5:0] ADDR_IV1         = 6'h05;  // RW  cfg_iv[95:64]
    localparam logic [5:0] ADDR_IV2         = 6'h06;  // RW  cfg_iv[63:32]
    localparam logic [5:0] ADDR_IV3         = 6'h07;  // RW  cfg_iv[31:0]
    localparam logic [5:0] ADDR_COUNTER_HI  = 6'h08;  // RW  cfg_counter[63:32]
    localparam logic [5:0] ADDR_COUNTER_LO  = 6'h09;  // RW  cfg_counter[31:0]
    localparam logic [5:0] ADDR_NUM_BLOCKS  = 6'h0A;  // RW  1..256
    localparam logic [5:0] ADDR_AES_CTRL    = 6'h0B;  // RW  AES_CONTROL (START e W1P)
    localparam logic [5:0] ADDR_AES_STATUS  = 6'h0C;  // RO  AES_STATUS
    localparam logic [5:0] ADDR_VERSION     = 6'h0D;  // RO  VERSION
    localparam logic [5:0] ADDR_SYS_CTRL    = 6'h0E;  // RW  SYSTEM_CONTROL
    localparam logic [5:0] ADDR_SYS_STATUS  = 6'h0F;  // RO  SYSTEM_STATUS

    // ------------------------------------------------------------------
    // Valores e campos
    // ------------------------------------------------------------------
    localparam logic [31:0] VERSION_VALUE = 32'h0001_0000;  // v1.0.0

    // SYSTEM_CONTROL (0x0E): [0] MEM_SEL_AES, [1] PLL_ENABLE, [3:2] PLL_DIV_SEL
    localparam int SYSCTRL_MEM_SEL  = 0;
    localparam int SYSCTRL_PLL_EN   = 1;
    localparam int SYSCTRL_DIV_LSB  = 2;      // PLL_DIV_SEL em [3:2]
    localparam logic [31:0] SYSCTRL_MASK = 32'h0000_000F;

    // PLL_DIV_SEL: 00 = /1, 01 = /2, 10 = /4, 11 = /8

    // SYSTEM_STATUS (0x0F): [0] PLL_LOCKED
    localparam int SYSSTAT_PLL_LOCKED = 0;

    // AES_CONTROL (0x0B): [0] START (W1P, le 0), [1] DECRYPT, [4:2] MODE
    localparam int AESCTRL_START    = 0;
    localparam int AESCTRL_DECRYPT  = 1;
    localparam int AESCTRL_MODE_LSB = 2;
    localparam logic [31:0] AESCTRL_RD_MASK = 32'h0000_001E;  // START nao e legivel

    // AES_STATUS (0x0C): [0] BUSY, [1] DONE, [2] ERROR, [11:3] BLOCKS_DONE
    localparam int AESSTAT_BUSY     = 0;
    localparam int AESSTAT_DONE     = 1;
    localparam int AESSTAT_ERROR    = 2;
    localparam int AESSTAT_BLK_LSB  = 3;

    // NUM_BLOCKS (0x0A): [8:0] (1 a 256)
    localparam logic [31:0] NUMBLK_MASK = 32'h0000_01FF;

    // MODE (AES_CONTROL[4:2]): ECB, CBC, PCBC, CFB, OFB, CTR (6 e 7 reservados)
    localparam logic [2:0] MODE_ECB  = 3'd0;
    localparam logic [2:0] MODE_CBC  = 3'd1;
    localparam logic [2:0] MODE_PCBC = 3'd2;
    localparam logic [2:0] MODE_CFB  = 3'd3;
    localparam logic [2:0] MODE_OFB  = 3'd4;
    localparam logic [2:0] MODE_CTR  = 3'd5;

endpackage
