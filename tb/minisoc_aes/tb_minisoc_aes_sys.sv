// tb_minisoc_aes_sys.sv
// Testbench modular de integracao da Semana 6: banco de registradores (Semana 5) + engine AES +
// memoria compartilhada, programados so pela reg-if, como o software faria pelo SPI.
// Verifica o contrato entre os blocos: KEY, IV, COUNTER, NUM_BLOCKS, MODE e DECRYPT chegam ao
// engine; START (W1P) dispara uma execucao; AES_STATUS reflete BUSY, DONE, ERROR e BLOCKS_DONE;
// MEM_SEL_AES transfere a memoria entre a interface externa e o engine. Usa os vetores do
// NIST SP 800-38A em ECB, CBC e CTR, cifra e decifra.
// regbank e engine usam o MESMO clock aqui; as travessias clk <-> sys_clk entram no minisoc_top
// (Semana 7).
// Pode rodar isolado (STANDALONE = 1) ou instanciado em tb_minisoc_w06 (STANDALONE = 0).

`timescale 1ns/1ps

module tb_minisoc_aes_sys #(
    parameter bit STANDALONE = 1'b1
);

    import minisoc_regs_pkg::*;

    logic         clk   = 1'b0;
    logic         rst_n = 1'b0;

    // reg-if
    logic         req = 1'b0, we = 1'b0;
    logic [6:0]   addr = 7'h0;
    logic [31:0]  wdata = 32'h0, rdata;
    logic         rvalid;

    // saidas do banco
    logic         pll_enable, mem_sel_aes, aes_start, aes_decrypt;
    logic [1:0]   pll_div_sel;
    logic [127:0] aes_key, aes_iv;
    logic [63:0]  aes_counter;
    logic [8:0]   aes_num_blocks;
    logic [2:0]   aes_mode;

    // status do engine
    logic         busy, done, error;
    logic [8:0]   blocks_done, blocks_done_gray;

    // memoria
    logic         ext_en = 1'b0, ext_we = 1'b0;
    logic [9:0]   ext_addr = 10'h0;
    logic [31:0]  ext_wdata = 32'h0, ext_rdata;
    logic         m_en, m_we;
    logic [9:0]   m_addr;
    logic [31:0]  m_wdata, m_rdata;

    always #5 clk = ~clk;

    minisoc_spi_regbank u_regbank (
        .clk (clk), .rst_n (rst_n),
        .req (req), .we (we), .addr (addr), .wdata (wdata), .rdata (rdata), .rvalid (rvalid),
        .pll_enable (pll_enable), .pll_div_sel (pll_div_sel), .mem_sel_aes (mem_sel_aes),
        .pll_locked (1'b0),
        .aes_key (aes_key), .aes_iv (aes_iv), .aes_counter (aes_counter),
        .aes_num_blocks (aes_num_blocks), .aes_mode (aes_mode), .aes_decrypt (aes_decrypt),
        .aes_start (aes_start),
        .aes_busy (busy), .aes_done (done), .aes_error (error), .aes_blocks_done (blocks_done)
    );

    minisoc_aes_top u_dut (
        .clk (clk), .rst_n (rst_n),
        .start (aes_start), .key (aes_key), .iv (aes_iv), .counter ({aes_iv[127:64], aes_counter}),
        .mode (aes_mode), .decrypt (aes_decrypt), .num_blocks (aes_num_blocks),
        .busy (busy), .done (done), .error (error),
        .blocks_done (blocks_done), .blocks_done_gray (blocks_done_gray),
        .mem_en (m_en), .mem_we (m_we), .mem_addr (m_addr), .mem_wdata (m_wdata), .mem_rdata (m_rdata)
    );

    minisoc_memory u_mem (
        .clk (clk), .mem_sel_aes (mem_sel_aes),
        .ext_en (ext_en), .ext_we (ext_we), .ext_addr (ext_addr), .ext_wdata (ext_wdata), .ext_rdata (ext_rdata),
        .aes_en (m_en), .aes_we (m_we), .aes_addr (m_addr), .aes_wdata (m_wdata), .aes_rdata (m_rdata)
    );

    // vetores NIST
    logic [127:0] nist_key, nist_iv, nist_ctr0;
    logic [127:0] nist_pt [0:3], nist_ecb [0:3], nist_cbc [0:3], nist_ctr [0:3];

    task automatic load_vectors();
        `include "minisoc_aes_nist_vectors.svh"
    endtask

    int checks = 0;
    int errors = 0;

    task automatic check_eq(input string tag, input logic [127:0] got, input logic [127:0] exp);
        checks++;
        if (got !== exp) begin
            errors++;
            $display("FAIL [aes_sys %s]: obtido %0h, esperado %0h", tag, got, exp);
        end
    endtask

    // ---------------- reg-if ----------------
    task automatic rb_write(input logic [6:0] a, input logic [31:0] d);
        @(posedge clk); #1;
        req = 1'b1; we = 1'b1; addr = a; wdata = d;
        @(posedge clk); #1;
        req = 1'b0; we = 1'b0;
    endtask

    task automatic rb_read(input logic [6:0] a, output logic [31:0] d);
        @(posedge clk); #1;
        req = 1'b1; we = 1'b0; addr = a;
        @(posedge clk); #1;
        req = 1'b0;
        d = rdata;
    endtask

    task automatic wr_128(input logic [6:0] a0, input logic [127:0] v);
        for (int w = 0; w < 4; w++)
            rb_write(a0 + 7'(w), v[127 - 32*w -: 32]);
    endtask

    // ---------------- memoria pela interface externa (mem_sel_aes = 0) ----------------
    task automatic ext_write(input logic [9:0] a, input logic [31:0] d);
        @(posedge clk); #1;
        ext_en = 1'b1; ext_we = 1'b1; ext_addr = a; ext_wdata = d;
        @(posedge clk); #1;
        ext_en = 1'b0; ext_we = 1'b0;
    endtask

    task automatic ext_read(input logic [9:0] a, output logic [31:0] d);
        @(posedge clk); #1;
        ext_en = 1'b1; ext_we = 1'b0; ext_addr = a;
        @(posedge clk); #1;
        ext_en = 1'b0;
        d = ext_rdata;
    endtask

    task automatic load_block(input int idx, input logic [127:0] b);
        for (int w = 0; w < 4; w++)
            ext_write(10'(idx * 4 + w), b[127 - 32*w -: 32]);
    endtask

    task automatic read_block(input int idx, output logic [127:0] b);
        logic [31:0] d;
        b = 128'h0;
        for (int w = 0; w < 4; w++) begin
            ext_read(10'(idx * 4 + w), d);
            b = {b[95:0], d};
        end
    endtask

    // programa uma operacao completa pela reg-if e espera DONE ou ERROR pelo AES_STATUS
    task automatic program_and_run(input logic [2:0] m, input logic d, input logic [127:0] k,
                                   input logic [127:0] i, input logic [127:0] c, input int n,
                                   output logic [31:0] status, output int polls);
        logic [31:0] st;
        wr_128(ADDR_KEY0, k);
        wr_128(ADDR_IV0, (m == 3'd5) ? {c[127:64], 64'h0} : i);
        rb_write(ADDR_COUNTER_HI, c[63:32]);
        rb_write(ADDR_COUNTER_LO, c[31:0]);
        rb_write(ADDR_NUM_BLOCKS, 32'(n));
        rb_write(ADDR_SYS_CTRL, 32'(1 << SYSCTRL_MEM_SEL));                 // o engine passa a ser o dono
        rb_write(ADDR_AES_CTRL, {27'h0, m, d, 1'b1});                       // MODE, DECRYPT e START
        polls = 0;
        st    = 32'h0;
        while (st[AESSTAT_DONE] !== 1'b1 && st[AESSTAT_ERROR] !== 1'b1 && polls < 5000) begin
            rb_read(ADDR_AES_STATUS, st);
            polls++;
        end
        status = st;
        rb_write(ADDR_SYS_CTRL, 32'h0);                                     // devolve a memoria
    endtask

    task automatic mode_case(input string tag, input logic [2:0] m, input logic d, input int n);
        logic [31:0] st;
        logic [127:0] in_blk [0:3];
        logic [127:0] exp_blk [0:3];
        logic [127:0] got;
        int polls;
        for (int i = 0; i < 4; i++) begin
            case (m)
                MODE_ECB: begin in_blk[i] = d ? nist_ecb[i] : nist_pt[i]; exp_blk[i] = d ? nist_pt[i] : nist_ecb[i]; end
                MODE_CBC: begin in_blk[i] = d ? nist_cbc[i] : nist_pt[i]; exp_blk[i] = d ? nist_pt[i] : nist_cbc[i]; end
                default:  begin in_blk[i] = d ? nist_ctr[i] : nist_pt[i]; exp_blk[i] = d ? nist_pt[i] : nist_ctr[i]; end
            endcase
            load_block(i, in_blk[i]);
        end
        program_and_run(m, d, nist_key, nist_iv, nist_ctr0, n, st, polls);
        check_eq({tag, ": DONE"}, st[AESSTAT_DONE], 1);
        check_eq({tag, ": ERROR"}, st[AESSTAT_ERROR], 0);
        check_eq({tag, ": BUSY"}, st[AESSTAT_BUSY], 0);
        check_eq({tag, ": BLOCKS_DONE"}, st[AESSTAT_BLK_LSB +: 9], n);
        for (int i = 0; i < 4; i++) begin
            read_block(i, got);
            check_eq($sformatf("%s: bloco %0d", tag, i), got, (i < n) ? exp_blk[i] : in_blk[i]);
        end
    endtask

    task automatic run_tests(output int out_checks, output int out_errors);
        logic [31:0] st, d32;
        logic [127:0] got;
        int polls, saw_busy;
        checks = 0;
        errors = 0;
        load_vectors();

        rst_n = 1'b0;
        repeat (4) @(posedge clk);
        #1;
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // 1. Estado inicial pela reg-if
        rb_read(ADDR_AES_STATUS, st);
        check_eq("AES_STATUS inicial", st, 0);

        // 2. NIST em cada modo e direcao, com 4 blocos
        mode_case("ECB enc 4 blocos", MODE_ECB, 1'b0, 4);
        mode_case("ECB dec 4 blocos", MODE_ECB, 1'b1, 4);
        mode_case("CBC enc 4 blocos", MODE_CBC, 1'b0, 4);
        mode_case("CBC dec 4 blocos", MODE_CBC, 1'b1, 4);
        mode_case("CTR enc 4 blocos", MODE_CTR, 1'b0, 4);
        mode_case("CTR dec 4 blocos", MODE_CTR, 1'b1, 4);

        // 3. Menos blocos que o carregado: 1 e 2
        mode_case("ECB enc 1 bloco", MODE_ECB, 1'b0, 1);
        mode_case("CBC enc 2 blocos", MODE_CBC, 1'b0, 2);
        mode_case("CTR enc 2 blocos", MODE_CTR, 1'b0, 2);

        // 4. BUSY visivel pela reg-if durante a operacao e DONE sticky depois
        load_block(0, nist_pt[0]);
        wr_128(ADDR_KEY0, nist_key);
        rb_write(ADDR_NUM_BLOCKS, 32'd1);
        rb_write(ADDR_SYS_CTRL, 32'(1 << SYSCTRL_MEM_SEL));
        rb_write(ADDR_AES_CTRL, {27'h0, MODE_ECB, 1'b0, 1'b1});
        saw_busy = 0;
        st = 32'h0;
        polls = 0;
        while (st[AESSTAT_DONE] !== 1'b1 && polls < 1000) begin
            rb_read(ADDR_AES_STATUS, st);
            if (st[AESSTAT_BUSY]) saw_busy++;
            polls++;
        end
        check_eq("BUSY visto pela reg-if", saw_busy > 0, 1);
        rb_write(ADDR_SYS_CTRL, 32'h0);
        repeat (30) @(posedge clk);
        rb_read(ADDR_AES_STATUS, st);
        check_eq("DONE sticky pela reg-if", st[AESSTAT_DONE], 1);
        check_eq("BUSY baixo no fim", st[AESSTAT_BUSY], 0);

        // 5. START le 0 e MODE/DECRYPT voltam como escritos
        rb_read(ADDR_AES_CTRL, d32);
        check_eq("AES_CONTROL: START le 0 e MODE ECB", d32, 0);
        rb_write(ADDR_AES_CTRL, {27'h0, MODE_CTR, 1'b1, 1'b0});            // sem START
        rb_read(ADDR_AES_CTRL, d32);
        check_eq("AES_CONTROL: MODE CTR, DECRYPT = 1", d32, {27'h0, MODE_CTR, 1'b1, 1'b0});
        rb_read(ADDR_AES_STATUS, st);
        check_eq("escrever sem START nao dispara", st[AESSTAT_BUSY], 0);

        // 6. Configuracao invalida pela reg-if: NUM_BLOCKS = 0 e modo reservado
        program_and_run(MODE_ECB, 1'b0, nist_key, 128'h0, 128'h0, 0, st, polls);
        check_eq("NUM_BLOCKS = 0: ERROR", st[AESSTAT_ERROR], 1);
        check_eq("NUM_BLOCKS = 0: DONE", st[AESSTAT_DONE], 0);
        program_and_run(3'd6, 1'b0, nist_key, 128'h0, 128'h0, 2, st, polls);
        check_eq("MODE 6: ERROR", st[AESSTAT_ERROR], 1);
        program_and_run(MODE_ECB, 1'b0, nist_key, 128'h0, 128'h0, 1, st, polls);
        check_eq("valido depois de erro: ERROR limpo", st[AESSTAT_ERROR], 0);
        check_eq("valido depois de erro: DONE", st[AESSTAT_DONE], 1);

        // 7. Reset geral
        rst_n = 1'b0;
        repeat (3) @(posedge clk);
        #1;
        rst_n = 1'b1;
        repeat (2) @(posedge clk);
        rb_read(ADDR_AES_STATUS, st);
        check_eq("pos-reset: AES_STATUS", st, 0);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de regbank + engine AES + memoria passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks de regbank + engine AES + memoria", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #100ms;
            $display("FAIL: watchdog em tb_minisoc_aes_sys");
            $finish;
        end
    end

endmodule
