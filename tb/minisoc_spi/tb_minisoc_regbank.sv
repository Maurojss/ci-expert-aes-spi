// tb_minisoc_regbank.sv
// Testbench modular do minisoc_spi_regbank (Semana 5), acessando a reg-if direto.
// Alinhado ao Block Guide MiniSoC AES v1.0.0 Secao 6.

`timescale 1ns/1ps

module tb_minisoc_regbank #(
    parameter bit STANDALONE = 1'b1
);

    import minisoc_regs_pkg::*;

    logic         clk   = 1'b0;
    logic         rst_n = 1'b0;

    logic         req   = 1'b0;
    logic         we    = 1'b0;
    logic [5:0]   addr  = 6'h0;
    logic [31:0]  wdata = 32'h0;
    logic [31:0]  rdata;
    logic         rvalid;

    logic         pll_enable;
    logic [1:0]   pll_div_sel;
    logic         mem_sel_aes;
    logic         pll_locked = 1'b0;

    logic [127:0] aes_key, aes_iv;
    logic [63:0]  aes_counter;
    logic [8:0]   aes_num_blocks;
    logic [2:0]   aes_mode;
    logic         aes_decrypt;
    logic         aes_start;

    logic         aes_busy = 1'b0, aes_done = 1'b0, aes_error = 1'b0;
    logic [8:0]   aes_blocks_done = 9'h0;

    always #5 clk = ~clk;

    minisoc_spi_regbank u_dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .req             (req),
        .we              (we),
        .addr            (addr),
        .wdata           (wdata),
        .rdata           (rdata),
        .rvalid          (rvalid),
        .pll_enable      (pll_enable),
        .pll_div_sel     (pll_div_sel),
        .mem_sel_aes     (mem_sel_aes),
        .pll_locked      (pll_locked),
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

    int checks = 0;
    int errors = 0;

    task automatic check_eq(input string tag, input logic [127:0] got, input logic [127:0] exp);
        checks++;
        if (got !== exp) begin
            errors++;
            $display("FAIL [regbank %s]: obtido %0h, esperado %0h", tag, got, exp);
        end
    endtask

    int start_pulses = 0;
    always @(posedge clk) if (aes_start === 1'b1) start_pulses++;

    task automatic rb_write(input logic [5:0] a, input logic [31:0] d);
        @(posedge clk); #1;
        req = 1'b1; we = 1'b1; addr = a; wdata = d;
        @(posedge clk); #1;
        req = 1'b0; we = 1'b0;
    endtask

    task automatic rb_read(input logic [5:0] a, output logic [31:0] d);
        @(posedge clk); #1;
        req = 1'b1; we = 1'b0; addr = a;
        @(posedge clk); #1;
        req = 1'b0;
        check_eq($sformatf("rvalid em 0x%02h", a), rvalid, 1);
        d = rdata;
    endtask

    task automatic rb_expect(input string tag, input logic [5:0] a, input logic [31:0] exp);
        logic [31:0] d;
        rb_read(a, d);
        check_eq({tag, $sformatf(" [0x%02h]", a)}, d, exp);
    endtask

    // Tabela de 11 registradores RW legiveis (KEY0..3, IV0..3, COUNTER_HI/LO, NUM_BLOCKS)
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

    task automatic run_tests(output int out_checks, output int out_errors);
        logic [31:0] d;
        logic [31:0] pat [0:3];
        int n0;
        checks = 0;
        errors = 0;
        init_tables();
        pat[0] = 32'hA5A5_A5A5; pat[1] = 32'h5A5A_5A5A; pat[2] = 32'hFFFF_FFFF; pat[3] = 32'h0000_0000;

        // 1. Reset
        rst_n = 1'b0;
        repeat (3) @(posedge clk);
        #1;
        check_eq("reset: aes_key", aes_key, 0);
        check_eq("reset: aes_iv", aes_iv, 0);
        check_eq("reset: aes_counter", aes_counter, 0);
        check_eq("reset: num_blocks", aes_num_blocks, 0);
        check_eq("reset: mode/decrypt", {aes_mode, aes_decrypt}, 0);
        check_eq("reset: pll", {pll_enable, pll_div_sel, mem_sel_aes}, 0);
        check_eq("reset: start", aes_start, 0);
        check_eq("reset: rvalid", rvalid, 0);
        rst_n = 1'b1;

        // 2. VERSION e valores de reset por leitura
        rb_expect("VERSION", ADDR_VERSION, VERSION_VALUE);
        rb_expect("SYS_CTRL reset", ADDR_SYS_CTRL, 0);
        rb_expect("AES_CTRL reset", ADDR_AES_CTRL, 0);
        for (int i = 0; i < N_PLAIN; i++)
            rb_expect("reset", p_addr[i], 0);

        // 3. Escrita e leitura com padroes (mascara por registrador)
        for (int p = 0; p < 4; p++) begin
            for (int i = 0; i < N_PLAIN; i++)
                rb_write(p_addr[i], pat[p]);
            for (int i = 0; i < N_PLAIN; i++)
                rb_expect($sformatf("padrao %0d", p), p_addr[i], pat[p] & p_mask[i]);
        end

        // 4. Valores unicos por registrador
        for (int i = 0; i < N_PLAIN; i++)
            rb_write(p_addr[i], 32'h1000_0000 + 32'(p_addr[i]) * 32'h0101);
        for (int i = 0; i < N_PLAIN; i++)
            rb_expect("unico", p_addr[i], (32'h1000_0000 + 32'(p_addr[i]) * 32'h0101) & p_mask[i]);

        // 5. Ordem das palavras: KEY0 = [127:96] ... ; IV0..3 ; COUNTER_HI/LO (64 bits)
        rb_write(ADDR_KEY0, 32'h2B7E_1516); rb_write(ADDR_KEY1, 32'h28AE_D2A6);
        rb_write(ADDR_KEY2, 32'hABF7_1588); rb_write(ADDR_KEY3, 32'h09CF_4F3C);
        check_eq("aes_key (FIPS-197 B)", aes_key, 128'h2B7E1516_28AED2A6_ABF71588_09CF4F3C);
        rb_write(ADDR_IV0, 32'h0001_0203); rb_write(ADDR_IV1, 32'h0405_0607);
        rb_write(ADDR_IV2, 32'h0809_0A0B); rb_write(ADDR_IV3, 32'h0C0D_0E0F);
        check_eq("aes_iv", aes_iv, 128'h00010203_04050607_08090A0B_0C0D0E0F);
        rb_write(ADDR_COUNTER_HI, 32'hF0F1_F2F3); rb_write(ADDR_COUNTER_LO, 32'hF4F5_F6F7);
        check_eq("aes_counter (64 bits)", aes_counter, 64'hF0F1F2F3_F4F5F6F7);
        rb_write(ADDR_NUM_BLOCKS, 32'hFFFF_FF00);
        check_eq("aes_num_blocks (9 bits)", aes_num_blocks, 9'h100);

        // 6. RO e enderecos reservados: escrita ignorada
        rb_write(ADDR_VERSION, 32'hFFFF_FFFF);
        rb_expect("VERSION RO", ADDR_VERSION, VERSION_VALUE);
        rb_write(ADDR_SYS_STATUS, 32'hFFFF_FFFF);
        rb_write(ADDR_AES_STATUS, 32'hFFFF_FFFF);
        rb_expect("SYS_STATUS RO", ADDR_SYS_STATUS, 0);
        rb_expect("AES_STATUS RO", ADDR_AES_STATUS, 0);
        rb_write(6'h10, 32'hFFFF_FFFF);
        rb_write(ADDR_NOP, 32'hFFFF_FFFF);
        rb_write(6'h3E, 32'hFFFF_FFFF);
        rb_expect("reservado 0x10", 6'h10, 0);
        rb_expect("reservado NOP", ADDR_NOP, 0);
        rb_expect("reservado 0x3E", 6'h3E, 0);
        check_eq("reservados nao alteram aes_key", aes_key, 128'h2B7E1516_28AED2A6_ABF71588_09CF4F3C);
        check_eq("reservados nao alteram pll", {pll_enable, pll_div_sel, mem_sel_aes}, 0);

        // 7. SYSTEM_CONTROL (0x0E): [0] MEM_SEL_AES, [1] PLL_ENABLE, [3:2] PLL_DIV_SEL
        rb_write(ADDR_SYS_CTRL, 32'h0000_0007);          // div=01, pll_en=1, mem_sel=1
        check_eq("SYS_CTRL: mem_sel_aes", mem_sel_aes, 1);
        check_eq("SYS_CTRL: pll_enable", pll_enable, 1);
        check_eq("SYS_CTRL: pll_div_sel", pll_div_sel, 2'b01);
        rb_expect("SYS_CTRL readback", ADDR_SYS_CTRL, 32'h0000_0007);
        rb_write(ADDR_SYS_CTRL, 32'hFFFF_FFFA);          // div=10, pll_en=1, mem_sel=0
        check_eq("SYS_CTRL 2: saidas", {pll_div_sel, pll_enable, mem_sel_aes}, 4'b10_1_0);
        rb_expect("SYS_CTRL mascara", ADDR_SYS_CTRL, 32'h0000_000A);
        rb_write(ADDR_SYS_CTRL, 32'h0);

        // 8. SYSTEM_STATUS
        pll_locked = 1'b1;
        rb_expect("SYS_STATUS locked=1", ADDR_SYS_STATUS, 32'h1);
        pll_locked = 1'b0;
        rb_expect("SYS_STATUS locked=0", ADDR_SYS_STATUS, 32'h0);

        // 9. AES_STATUS
        aes_busy = 1'b1;
        rb_expect("AES_STATUS busy", ADDR_AES_STATUS, 32'h1);
        aes_busy = 1'b0; aes_done = 1'b1;
        rb_expect("AES_STATUS done", ADDR_AES_STATUS, 32'h2);
        aes_done = 1'b0; aes_error = 1'b1;
        rb_expect("AES_STATUS error", ADDR_AES_STATUS, 32'h4);
        aes_error = 1'b0; aes_blocks_done = 9'h1A5;
        rb_expect("AES_STATUS blocks_done", ADDR_AES_STATUS, 32'h1A5 << AESSTAT_BLK_LSB);
        aes_busy = 1'b1; aes_done = 1'b1; aes_error = 1'b1; aes_blocks_done = 9'h1FF;
        rb_expect("AES_STATUS tudo", ADDR_AES_STATUS, (32'h1FF << AESSTAT_BLK_LSB) | 32'h7);
        aes_busy = 1'b0; aes_done = 1'b0; aes_error = 1'b0; aes_blocks_done = 9'h0;

        // 10. AES_CONTROL: MODE/DECRYPT sem START nao disparam
        n0 = start_pulses;
        rb_write(ADDR_AES_CTRL, {27'h0, MODE_CTR, 1'b1, 1'b0});
        check_eq("AES_CTRL sem START: aes_mode", aes_mode, MODE_CTR);
        check_eq("AES_CTRL sem START: aes_decrypt", aes_decrypt, 1);
        repeat (3) @(posedge clk);
        check_eq("AES_CTRL sem START: nenhum pulso", start_pulses, n0);
        rb_expect("AES_CTRL readback", ADDR_AES_CTRL, {27'h0, MODE_CTR, 1'b1, 1'b0});

        // 11. START: pulso unico de um ciclo, com mode/decrypt ja validos
        rb_write(ADDR_AES_CTRL, {27'h0, MODE_CBC, 1'b0, 1'b1});
        check_eq("START: pulso presente", aes_start, 1);
        check_eq("START: aes_mode junto", aes_mode, MODE_CBC);
        check_eq("START: aes_decrypt junto", aes_decrypt, 0);
        @(posedge clk); #1;
        check_eq("START: pulso dura 1 ciclo", aes_start, 0);
        repeat (3) @(posedge clk);
        check_eq("START: exatamente 1 pulso", start_pulses, n0 + 1);
        rb_expect("START le 0", ADDR_AES_CTRL, {27'h0, MODE_CBC, 1'b0, 1'b0});

        // 12. Dois START seguidos geram dois pulsos
        n0 = start_pulses;
        rb_write(ADDR_AES_CTRL, 32'h1);
        rb_write(ADDR_AES_CTRL, 32'h1);
        repeat (3) @(posedge clk);
        check_eq("START duplo: 2 pulsos", start_pulses, n0 + 2);

        // 13. Leitura nao gera pulso de escrita e req com we=1 nao gera rvalid
        @(posedge clk); #1;
        req = 1'b1; we = 1'b1; addr = ADDR_KEY0; wdata = 32'h1234_5678;
        @(posedge clk); #1;
        req = 1'b0; we = 1'b0;
        check_eq("escrita: rvalid em 0", rvalid, 0);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de minisoc_spi_regbank passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks de minisoc_spi_regbank", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #5ms;
            $display("FAIL: watchdog em tb_minisoc_regbank");
            $finish;
        end
    end

endmodule
