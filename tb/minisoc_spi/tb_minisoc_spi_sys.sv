// tb_minisoc_spi_sys.sv
// Testbench modular de integracao da Semana 5: minisoc_spi + minisoc_pll_mock.
// Alinhado ao Block Guide MiniSoC AES v1.0.0 (Secoes 4.1, 5, 6 e 9).

`timescale 1ns/1ps

module tb_minisoc_spi_sys #(
    parameter bit STANDALONE   = 1'b1,
    parameter int SCLK_HALF_NS = 20
);

    import minisoc_regs_pkg::*;

    // ---------------- sinais ----------------
    logic         clk      = 1'b0;
    logic         rst_n    = 1'b0;
    logic         spi_sclk = 1'b0;
    logic         spi_cs_n = 1'b1;
    logic         spi_mosi = 1'b0;
    logic         spi_miso;

    logic         pll_enable;
    logic [1:0]   pll_div_sel;
    logic         pll_locked;
    logic         sys_clk;
    logic         mem_sel_aes;

    logic [127:0] aes_key, aes_iv;
    logic [63:0]  aes_counter;
    logic [8:0]   aes_num_blocks;
    logic [2:0]   aes_mode;
    logic         aes_decrypt;
    logic         aes_start;

    logic         aes_busy = 1'b0, aes_done = 1'b0, aes_error = 1'b0;
    logic [8:0]   aes_blocks_done = 9'h0;

    always #5 clk = ~clk;

    minisoc_spi u_dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .spi_sclk        (spi_sclk),
        .spi_cs_n        (spi_cs_n),
        .spi_mosi        (spi_mosi),
        .spi_miso        (spi_miso),
        .pll_enable      (pll_enable),
        .pll_div_sel     (pll_div_sel),
        .pll_locked      (pll_locked),
        .mem_sel_aes     (mem_sel_aes),
        .aes_key         (aes_key),
        .aes_iv          (aes_iv),
        .aes_counter     (aes_counter),
        .aes_num_blocks  (aes_num_blocks),
        .aes_mode        (aes_mode),
        .aes_decrypt     (aes_decrypt),
        .aes_start       (aes_start),
        .aes_busy        (aes_busy),
        .aes_done        (aes_done),
        .aes_error       (aes_error),
        .aes_blocks_done (aes_blocks_done)
    );

    minisoc_pll_mock u_pll (
        .clk     (clk),
        .rst_n   (rst_n),
        .enable  (pll_enable),
        .div_sel (pll_div_sel),
        .sys_clk (sys_clk),
        .locked  (pll_locked)
    );

    `include "minisoc_spi_bfm.svh"

    // ---------------- verificacao ----------------
    int checks = 0;
    int errors = 0;

    task automatic check_eq(input string tag, input logic [127:0] got, input logic [127:0] exp);
        checks++;
        if (got !== exp) begin
            errors++;
            $display("FAIL [spi_sys/%0dns %s]: obtido %0h, esperado %0h", SCLK_HALF_NS, tag, got, exp);
        end
    endtask

    task automatic rd_expect(input string tag, input logic [5:0] a, input logic [31:0] exp);
        logic [31:0] d;
        spi_read32(a, d);
        check_eq({tag, $sformatf(" [0x%02h]", a)}, d, exp);
    endtask

    int start_pulses = 0;
    always @(posedge clk) if (aes_start === 1'b1) start_pulses++;

    int sys_edges = 0;
    always @(posedge sys_clk) sys_edges++;

    int unlock_events = 0;
    always @(negedge pll_locked) unlock_events++;

    // Tabela de 11 registradores RW (KEY0..3, IV0..3, COUNTER_HI/LO, NUM_BLOCKS)
    localparam int N_PLAIN = 11;
    logic [5:0]  p_addr [0:N_PLAIN-1];
    logic [31:0] p_mask [0:N_PLAIN-1];

    task automatic init_tables();
        p_addr[0]  = ADDR_KEY0;       p_mask[0]  = 32'hFFFF_FFFF;
        p_addr[1]  = ADDR_KEY1;       p_mask[1]  = 32'hFFFF_FFFF;
        p_addr[2]  = ADDR_KEY2;       p_mask[2]  = 32'hFFFF_FFFF;
        p_addr[3]  = ADDR_KEY3;       p_mask[3]  = 32'hFFFF_FFFF;
        p_addr[4]  = ADDR_IV0;        p_mask[4]  = 32'hFFFF_FFFF;
        p_addr[5]  = ADDR_IV1;        p_mask[5]  = 32'hFFFF_FFFF;
        p_addr[6]  = ADDR_IV2;        p_mask[6]  = 32'hFFFF_FFFF;
        p_addr[7]  = ADDR_IV3;        p_mask[7]  = 32'hFFFF_FFFF;
        p_addr[8]  = ADDR_COUNTER_HI; p_mask[8]  = 32'hFFFF_FFFF;
        p_addr[9]  = ADDR_COUNTER_LO; p_mask[9]  = 32'hFFFF_FFFF;
        p_addr[10] = ADDR_NUM_BLOCKS; p_mask[10] = NUMBLK_MASK;
    endtask

    // Passo 8/9: escreve SYSTEM_CONTROL e espera PLL_LOCKED lendo SYSTEM_STATUS pelo SPI
    // SYSTEM_CONTROL: [0]=MEM_SEL_AES, [1]=PLL_ENABLE, [3:2]=PLL_DIV_SEL
    task automatic pll_program(input string tag, input logic [1:0] div, output int polls);
        logic [31:0] d;
        polls = 0;
        d     = 32'h0;
        spi_write32(ADDR_SYS_CTRL, {28'h0, div, 1'b1, 1'b0});
        while (d[SYSSTAT_PLL_LOCKED] !== 1'b1 && polls < 60) begin
            spi_read32(ADDR_SYS_STATUS, d);
            polls++;
        end
        check_eq({tag, ": PLL_LOCKED visto pelo SPI"}, d[SYSSTAT_PLL_LOCKED], 1);
    endtask

    task automatic run_tests(output int out_checks, output int out_errors);
        logic [31:0] pat [0:3];
        int          polls, n0, base;
        checks = 0;
        errors = 0;
        init_tables();
        pat[0] = 32'hA5A5_A5A5; pat[1] = 32'h5A5A_5A5A; pat[2] = 32'hFFFF_FFFF; pat[3] = 32'h0000_0000;

        // 1. Reset (cs_n alto durante o reset)
        rst_n = 1'b0; spi_cs_n = 1'b1;
        repeat (5) @(posedge clk);
        #1;
        check_eq("reset: pll_enable", pll_enable, 0);
        check_eq("reset: locked", pll_locked, 0);
        check_eq("reset: sys_clk", sys_clk, 0);
        check_eq("reset: miso", spi_miso, 0);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);

        // 2. VERSION e valores de reset, por SPI
        rd_expect("VERSION", ADDR_VERSION, VERSION_VALUE);
        rd_expect("SYS_CTRL reset", ADDR_SYS_CTRL, 0);
        rd_expect("SYS_STATUS reset", ADDR_SYS_STATUS, 0);
        rd_expect("AES_CTRL reset", ADDR_AES_CTRL, 0);
        for (int i = 0; i < N_PLAIN; i++)
            rd_expect("reset", p_addr[i], 0);

        // 3. Escrita e leitura de todos os registradores RW (4 padroes)
        for (int p = 0; p < 4; p++) begin
            for (int i = 0; i < N_PLAIN; i++)
                spi_write32(p_addr[i], pat[p]);
            for (int i = 0; i < N_PLAIN; i++)
                rd_expect($sformatf("padrao %0d", p), p_addr[i], pat[p] & p_mask[i]);
        end

        // 4. Valores unicos por registrador, escritos em sequencia sem pausa
        for (int i = 0; i < N_PLAIN; i++)
            spi_write32(p_addr[i], 32'h2000_0000 + 32'(p_addr[i]) * 32'h0101);
        for (int i = 0; i < N_PLAIN; i++)
            rd_expect("unico", p_addr[i], (32'h2000_0000 + 32'(p_addr[i]) * 32'h0101) & p_mask[i]);

        // 5. Saidas AES e ordem das palavras (vetor do Apendice B do FIPS-197)
        spi_write32(ADDR_KEY0, 32'h2B7E_1516); spi_write32(ADDR_KEY1, 32'h28AE_D2A6);
        spi_write32(ADDR_KEY2, 32'hABF7_1588); spi_write32(ADDR_KEY3, 32'h09CF_4F3C);
        repeat (6) @(posedge clk);
        check_eq("aes_key", aes_key, 128'h2B7E1516_28AED2A6_ABF71588_09CF4F3C);
        spi_write32(ADDR_COUNTER_HI, 32'h1122_3344); spi_write32(ADDR_COUNTER_LO, 32'h5566_7788);
        repeat (6) @(posedge clk);
        check_eq("aes_counter", aes_counter, 64'h11223344_55667788);
        spi_write32(ADDR_NUM_BLOCKS, 32'h0000_0100);
        repeat (6) @(posedge clk);
        check_eq("aes_num_blocks", aes_num_blocks, 9'h100);

        // 6. Leitura em duas transacoes: o pedido encadeado devolve o valor ANTERIOR (RWb=1)
        spi_write32(ADDR_KEY0, 32'hAAAA_0001);
        spi_write32(ADDR_KEY1, 32'hBBBB_0002);
        begin
            logic [47:0] rx1, rx2, rx3;
            spi_xfer({8'h00, 1'b1, ADDR_KEY0, 1'b0, 32'h0}, 40, rx1); // pede KEY0
            spi_xfer({8'h00, 1'b1, ADDR_KEY1, 1'b0, 32'h0}, 40, rx2); // devolve KEY0, pede KEY1
            spi_xfer({8'h00, 1'b1, ADDR_NOP,  1'b0, 32'h0}, 40, rx3); // devolve KEY1
            check_eq("encadeado: KEY0", rx2[31:0], 32'hAAAA_0001);
            check_eq("encadeado: KEY1", rx3[31:0], 32'hBBBB_0002);
        end

        // 7. Escrita de registrador RO e de endereco reservado e ignorada
        spi_write32(ADDR_VERSION, 32'hFFFF_FFFF);
        spi_write32(6'h30, 32'hFFFF_FFFF);
        rd_expect("VERSION apos escrita", ADDR_VERSION, VERSION_VALUE);
        rd_expect("reservado 0x30", 6'h30, 0);
        rd_expect("NOP como leitura", ADDR_NOP, 0);

        // 8. AES_STATUS vindo do stub do engine
        aes_busy = 1'b1; aes_blocks_done = 9'h0A5;
        rd_expect("AES_STATUS busy", ADDR_AES_STATUS, (32'h0A5 << AESSTAT_BLK_LSB) | 32'h1);
        aes_busy = 1'b0; aes_done = 1'b1;
        rd_expect("AES_STATUS done", ADDR_AES_STATUS, (32'h0A5 << AESSTAT_BLK_LSB) | 32'h2);
        aes_done = 1'b0; aes_error = 1'b1; aes_blocks_done = 9'h0;
        rd_expect("AES_STATUS error", ADDR_AES_STATUS, 32'h4);
        aes_error = 1'b0;

        // 9. AES_CONTROL: START como pulso unico, mode e decrypt junto
        n0 = start_pulses;
        spi_write32(ADDR_AES_CTRL, {27'h0, MODE_CTR, 1'b1, 1'b0});
        repeat (6) @(posedge clk);
        check_eq("AES_CTRL sem START: sem pulso", start_pulses, n0);
        check_eq("AES_CTRL: mode CTR", aes_mode, MODE_CTR);
        check_eq("AES_CTRL: decrypt", aes_decrypt, 1);
        spi_write32(ADDR_AES_CTRL, {27'h0, MODE_CBC, 1'b0, 1'b1});
        repeat (6) @(posedge clk);
        check_eq("START: exatamente 1 pulso", start_pulses, n0 + 1);
        check_eq("START: mode CBC", aes_mode, MODE_CBC);
        check_eq("START: decrypt 0", aes_decrypt, 0);
        rd_expect("START le 0", ADDR_AES_CTRL, {27'h0, MODE_CBC, 1'b0, 1'b0});

        // 10. PLL: antes de habilitar, nada acontece
        rd_expect("PLL desabilitado: status", ADDR_SYS_STATUS, 0);
        base = sys_edges;
        repeat (30) @(posedge clk);
        check_eq("PLL desabilitado: sem sys_clk", sys_edges, base);

        // 11. Passos 8 e 9: habilita, escolhe o divisor e espera PLL_LOCKED pelo SPI
        for (int div = 0; div < 4; div++) begin
            int e0;
            e0 = unlock_events;
            pll_program($sformatf("div /%0d", 1 << div), div[1:0], polls);
            check_eq($sformatf("div /%0d: pll_div_sel", 1 << div), pll_div_sel, div);
            check_eq($sformatf("div /%0d: locked", 1 << div), pll_locked, 1);
            if (div > 0)
                check_eq($sformatf("div /%0d: locked caiu na reconfiguracao", 1 << div), unlock_events - e0, 1);
            @(posedge clk); #1;
            sys_edges = 0;
            repeat (64) @(posedge clk);
            #1;
            check_eq($sformatf("div /%0d: flancos de sys_clk em 64 ciclos", 1 << div), sys_edges, 64 >> div);
            rd_expect($sformatf("div /%0d: SYS_CTRL", 1 << div), ADDR_SYS_CTRL, {28'h0, div[1:0], 1'b1, 1'b0});
        end

        // 12. MEM_SEL_AES ([0]=1, [1]=PLL_EN=1, [3:2]=div=00 -> 0x0000_0003)
        spi_write32(ADDR_SYS_CTRL, 32'h0000_0003);
        repeat (6) @(posedge clk);
        check_eq("MEM_SEL_AES", mem_sel_aes, 1);
        spi_write32(ADDR_SYS_CTRL, 32'h0000_0002);
        repeat (6) @(posedge clk);
        check_eq("MEM_SEL_AES limpo", mem_sel_aes, 0);

        // 13. Desabilita o PLL pelo SPI
        spi_write32(ADDR_SYS_CTRL, 32'h0);
        repeat (6) @(posedge clk);
        check_eq("PLL desabilitado: locked", pll_locked, 0);
        rd_expect("PLL desabilitado: status", ADDR_SYS_STATUS, 0);

        // 14. Reset geral: tudo volta ao padrao
        rst_n = 1'b0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);
        #1;
        check_eq("pos-reset: aes_key", aes_key, 0);
        check_eq("pos-reset: pll_enable", pll_enable, 0);
        rd_expect("pos-reset: VERSION", ADDR_VERSION, VERSION_VALUE);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de minisoc_spi + minisoc_pll_mock passaram (sclk meio periodo %0d ns)", c, SCLK_HALF_NS);
            else
                $display("FAIL: %0d erro(s) em %0d checks de minisoc_spi + minisoc_pll_mock", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #50ms;
            $display("FAIL: watchdog em tb_minisoc_spi_sys");
            $finish;
        end
    end

endmodule
