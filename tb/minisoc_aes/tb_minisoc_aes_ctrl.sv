// tb_minisoc_aes_ctrl.sv
// Testbench modular do controle do minisoc_aes_top (Semana 6): FSM, status e casos de erro.
// Verifica: estado de reset, sequencia de BUSY, DONE e BLOCKS_DONE (inclusive codigo Gray),
// DONE sticky ate o proximo START, configuracoes invalidas (NUM_BLOCKS fora de 1..256, modos
// reservados e ainda nao implementados) sem tocar na memoria, START ignorado com BUSY = 1,
// captura da configuracao no START, blocos alem de NUM_BLOCKS intactos, reset no meio de uma
// operacao e CTR com DECRYPT = 1.
// Pode rodar isolado (STANDALONE = 1) ou instanciado em tb_minisoc_w06 (STANDALONE = 0).

`timescale 1ns/1ps

module tb_minisoc_aes_ctrl #(
    parameter bit STANDALONE = 1'b1
);

    `include "minisoc_aes_env.svh"

    localparam logic [2:0] MODE_ECB = 3'd0;
    localparam logic [2:0] MODE_CBC = 3'd1;
    localparam logic [2:0] MODE_CTR = 3'd5;

    localparam logic [127:0] K0 = 128'h2b7e151628aed2a6abf7158809cf4f3c;
    localparam logic [127:0] P0 = 128'h6bc1bee22e409f96e93d7e117393172a;
    localparam logic [127:0] C0 = 128'h3ad77bb40d7a3660a89ecaf32466ef97;   // ECB(K0, P0)

    // Monitor: BLOCKS_DONE so sobe de 1 em 1 e o Gray muda um bit por vez
    int mon_viol = 0;
    logic [8:0] mon_prev = 9'h0;
    logic [8:0] mon_prev_gray = 9'h0;
    always @(posedge clk) begin
        if (rst_n) begin
            if (blocks_done !== mon_prev && blocks_done !== mon_prev + 9'd1 && blocks_done !== 9'h0)
                mon_viol++;
            if ($countones(blocks_done_gray ^ mon_prev_gray) > 1)
                mon_viol++;
            if (blocks_done_gray !== (blocks_done ^ (blocks_done >> 1)))
                mon_viol++;
        end
        mon_prev      <= blocks_done;
        mon_prev_gray <= blocks_done_gray;
    end

    // Pulsos de START contados dentro do engine nao existem; observamos a FSM por busy
    task automatic fill_memory(input int n, input logic [127:0] seed_val);
        for (int i = 0; i < n; i++)
            load_block(i, seed_val + 128'(i));
    endtask

    task automatic expect_mem(input string tag, input int idx, input logic [127:0] exp);
        logic [127:0] got;
        read_block(idx, got);
        check_eq(tag, got, exp);
    endtask

    // configuracao invalida: ERROR sobe, DONE nao, memoria intacta
    task automatic invalid_case(input string tag, input logic [2:0] m, input int n);
        int cyc;
        fill_memory(2, 128'hA0);
        configure(m, 1'b0, K0, 128'h0, 128'h0, n);
        run_engine(cyc);
        check_eq({tag, ": error"}, error, 1);
        check_eq({tag, ": done"}, done, 0);
        check_eq({tag, ": busy"}, busy, 0);
        check_eq({tag, ": blocks_done"}, blocks_done, 0);
        expect_mem({tag, ": bloco 0 intacto"}, 0, 128'hA0);
        expect_mem({tag, ": bloco 1 intacto"}, 1, 128'hA1);
    endtask

    task automatic run_tests(output int out_checks, output int out_errors);
        int cyc, seen_busy, base_viol;
        logic [127:0] got;
        logic [127:0] snap [0:3];
        checks = 0;
        errors = 0;
        env_reset();

        // 1. Estado de reset
        check_eq("reset: busy", busy, 0);
        check_eq("reset: done", done, 0);
        check_eq("reset: error", error, 0);
        check_eq("reset: blocks_done", blocks_done, 0);
        check_eq("reset: mem_en", aes_en, 0);

        // 2. Execucao valida de 3 blocos: sequencia de status
        fill_memory(4, P0);
        configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 3);
        mem_sel_aes = 1'b1;
        base_viol = mon_viol;
        pulse_start();
        check_eq("START: busy sobe", busy, 1);
        check_eq("START: done limpo", done, 0);
        check_eq("START: blocks_done zerado", blocks_done, 0);
        wait_idle(2000, cyc);
        mem_sel_aes = 1'b0;
        check_eq("fim: done", done, 1);
        check_eq("fim: error", error, 0);
        check_eq("fim: busy", busy, 0);
        check_eq("fim: blocks_done", blocks_done, 3);
        check_eq("fim: blocks_done_gray", blocks_done_gray, 9'b000000010);   // gray(3) = 010
        check_eq("monitor de BLOCKS_DONE e Gray", mon_viol - base_viol, 0);
        expect_mem("bloco 0 cifrado", 0, C0);
        expect_mem("bloco alem de NUM_BLOCKS intacto", 3, P0 + 128'd3);
        $display("INFO: 3 blocos em %0d ciclos (CHECK + KEYEXP + 3 x bloco + DONE)", cyc);

        // 3. DONE sticky: continua em 1 enquanto ocioso
        repeat (20) @(posedge clk);
        #1;
        check_eq("DONE sticky", done, 1);

        // 4. Novo START aceito limpa DONE
        mem_sel_aes = 1'b1;
        pulse_start();
        check_eq("novo START: done limpo", done, 0);
        check_eq("novo START: blocks_done zerado", blocks_done, 0);
        wait_idle(2000, cyc);
        mem_sel_aes = 1'b0;
        check_eq("novo START: done de novo", done, 1);

        // 5. Configuracoes invalidas
        invalid_case("NUM_BLOCKS = 0", MODE_ECB, 0);
        invalid_case("NUM_BLOCKS = 257", MODE_ECB, 257);
        invalid_case("NUM_BLOCKS = 511", MODE_CBC, 511);
        invalid_case("MODE reservado 6", 3'd6, 2);
        invalid_case("MODE reservado 7", 3'd7, 2);
        invalid_case("MODE PCBC (Semana 10)", 3'd2, 2);
        invalid_case("MODE CFB (Semana 10)", 3'd3, 2);
        invalid_case("MODE OFB (Semana 10)", 3'd4, 2);

        // 6. Erro limpo por um START valido seguinte
        fill_memory(1, P0);
        configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 1);
        run_engine(cyc);
        check_eq("apos erro: error limpo", error, 0);
        check_eq("apos erro: done", done, 1);
        expect_mem("apos erro: bloco cifrado", 0, C0);

        // 7. Limites validos: NUM_BLOCKS = 1 e 256 aceitos
        fill_memory(1, P0);
        configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 1);
        run_engine(cyc);
        check_eq("NUM_BLOCKS = 1: sem erro", error, 0);
        configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 256);
        run_engine(cyc);
        check_eq("NUM_BLOCKS = 256: sem erro", error, 0);
        check_eq("NUM_BLOCKS = 256: blocks_done", blocks_done, 256);
        check_eq("NUM_BLOCKS = 256: blocks_done_gray", blocks_done_gray, 9'h100 ^ (9'h100 >> 1));

        // 8. START com BUSY = 1 e ignorado; configuracao e capturada no ciclo do START
        fill_memory(4, P0);
        configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 4);
        mem_sel_aes = 1'b1;
        pulse_start();
        // logo apos o START (estado CHECK): muda toda a configuracao e manda outro START
        key = 128'hFFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF;
        mode = MODE_CTR; decrypt = 1'b1; num_blocks = 9'd1;
        iv = 128'h1; counter = 128'h2;
        start = 1'b1;
        @(posedge clk); #1;
        start = 1'b0;
        repeat (30) @(posedge clk);
        #1;
        check_eq("START em CHECK ignorado: ainda ocupado", busy, 1);
        pulse_start();                                      // outro START no meio da operacao
        wait_idle(2000, cyc);
        mem_sel_aes = 1'b0;
        check_eq("START ignorado: blocks_done = NUM_BLOCKS original", blocks_done, 4);
        check_eq("START ignorado: done", done, 1);
        begin
            logic [127:0] got0, got3, ref3;
            read_block(0, got0);
            read_block(3, got3);
            check_eq("config capturada: bloco 0 (ECB, chave original)", got0, C0);
            // referencia: a mesma execucao sem perturbar a configuracao
            fill_memory(4, P0);
            configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 4);
            run_engine(cyc);
            read_block(3, ref3);
            check_eq("config capturada: bloco 3 igual a execucao limpa", got3, ref3);
        end

        // 9. CTR com DECRYPT = 1 igual a CTR com DECRYPT = 0
        begin
            logic [127:0] enc_res, dec_res;
            fill_memory(2, P0);
            configure(MODE_CTR, 1'b0, K0, 128'h0, 128'hF0F1F2F3F4F5F6F7F8F9FAFBFCFDFEFF, 2);
            run_engine(cyc);
            read_block(0, enc_res);
            fill_memory(2, P0);
            configure(MODE_CTR, 1'b1, K0, 128'h0, 128'hF0F1F2F3F4F5F6F7F8F9FAFBFCFDFEFF, 2);
            run_engine(cyc);
            read_block(0, dec_res);
            check_eq("CTR: DECRYPT ignorado", dec_res, enc_res);
            check_eq("CTR: NIST bloco 0", enc_res, 128'h874d6191b620e3261bef6864990db6ce);
        end

        // 10. Reset no meio de uma operacao
        fill_memory(4, P0);
        configure(MODE_CBC, 1'b0, K0, 128'h0, 128'h0, 4);
        mem_sel_aes = 1'b1;
        pulse_start();
        repeat (40) @(posedge clk);
        #1;
        check_eq("antes do reset: busy", busy, 1);
        rst_n = 1'b0;
        #2;
        check_eq("reset: busy cai", busy, 0);
        check_eq("reset: blocks_done zerado", blocks_done, 0);
        @(posedge clk); #1;
        rst_n = 1'b1;
        mem_sel_aes = 1'b0;
        repeat (3) @(posedge clk);
        #1;
        check_eq("apos reset: done", done, 0);
        check_eq("apos reset: error", error, 0);
        fill_memory(1, P0);
        configure(MODE_ECB, 1'b0, K0, 128'h0, 128'h0, 1);
        run_engine(cyc);
        expect_mem("apos reset: engine volta a funcionar", 0, C0);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks do controle de minisoc_aes_top passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks do controle de minisoc_aes_top", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #100ms;
            $display("FAIL: watchdog em tb_minisoc_aes_ctrl");
            $finish;
        end
    end

endmodule
