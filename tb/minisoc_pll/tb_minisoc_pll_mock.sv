// tb_minisoc_pll_mock.sv
// Testbench modular do minisoc_pll_mock (Semana 5).
// Verifica: reset, enable/lock com latencia pseudoaleatoria reprodutivel (modelo em
// LFSR dentro do proprio TB), divisores /1 /2 /4 /8, queda de locked e bloqueio de
// sys_clk na reconfiguracao e no disable, enable curto demais e reproducao apos reset.
// Pode rodar isolado (STANDALONE = 1) ou instanciado em tb_minisoc_w05 (STANDALONE = 0).

`timescale 1ns/1ps

module tb_minisoc_pll_mock #(
    parameter bit STANDALONE = 1'b1
);

    localparam logic [15:0] SEED      = 16'hACE1;
    localparam int          LOCK_MIN  = 8;
    localparam int          LOCK_BITS = 5;
    localparam int          LOCK_MAX  = LOCK_MIN + (1 << LOCK_BITS) - 1;
    localparam int          WINDOW    = 64;     // ciclos de clk por medicao de frequencia

    logic       clk     = 1'b0;
    logic       rst_n   = 1'b0;
    logic       enable  = 1'b0;
    logic [1:0] div_sel = 2'b00;
    logic       sys_clk;
    logic       locked;

    always #5 clk = ~clk;

    minisoc_pll_mock #(
        .SEED      (SEED),
        .LOCK_MIN  (LOCK_MIN),
        .LOCK_BITS (LOCK_BITS)
    ) u_dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .enable  (enable),
        .div_sel (div_sel),
        .sys_clk (sys_clk),
        .locked  (locked)
    );

    int sys_edges = 0;
    always @(posedge sys_clk) sys_edges++;

    int checks = 0;
    int errors = 0;

    task automatic check_eq(input string tag, input longint got, input longint exp);
        checks++;
        if (got !== exp) begin
            errors++;
            $display("FAIL [pll %s]: obtido %0d, esperado %0d", tag, got, exp);
        end
    endtask

    task automatic check_true(input string tag, input bit cond);
        checks++;
        if (!cond) begin
            errors++;
            $display("FAIL [pll %s]", tag);
        end
    endtask

    // Modelo de referencia da latencia: LFSR Galois 16 bits (0xB400), 16 passos por lock
    function automatic logic [15:0] lfsr_adv(input logic [15:0] s);
        logic [15:0] v;
        v = s;
        for (int i = 0; i < 16; i++)
            v = {1'b0, v[15:1]} ^ (v[0] ? 16'hB400 : 16'h0000);
        return v;
    endfunction

    // Latencia esperada do k-esimo lock desde o reset (k = 1 e o primeiro)
    function automatic int exp_tgt(input int k);
        logic [15:0] s;
        s = SEED;
        for (int i = 0; i < k; i++) s = lfsr_adv(s);
        return LOCK_MIN + int'(s[LOCK_BITS-1:0]);
    endfunction

    // Conta ciclos de clk a partir da borda que amostrou a nova configuracao (E0)
    // ate locked subir; devolve n = numero de bordas depois de E0.
    task automatic count_to_lock(output int n);
        n = 0;
        while (locked !== 1'b1 && n < LOCK_MAX + 20) begin
            @(posedge clk); #1;
            n++;
        end
    endtask

    // Mede flancos de subida de sys_clk em WINDOW ciclos de clk
    task automatic measure_edges(output int cnt);
        sys_edges = 0;
        repeat (WINDOW) @(posedge clk);
        #1;
        cnt = sys_edges;
    endtask

    // Habilita o PLL com a divisao `d` e confere a latencia do k-esimo lock
    task automatic enable_and_check(input string tag, input logic [1:0] d, input int k);
        int n;
        @(posedge clk); #1;
        enable  = 1'b1;
        div_sel = d;
        @(posedge clk); #1;                 // E0
        check_eq({tag, " locked ainda 0 em E0"}, locked, 0);
        count_to_lock(n);
        check_eq({tag, " latencia de lock"}, n, exp_tgt(k));
        check_true({tag, " latencia dentro de [MIN,MAX]"}, n >= LOCK_MIN && n <= LOCK_MAX);
    endtask

    // Confere a frequencia de sys_clk: WINDOW / divisor flancos
    task automatic check_freq(input string tag, input logic [1:0] d);
        int cnt;
        measure_edges(cnt);
        check_eq({tag, " flancos de sys_clk"}, cnt, WINDOW >> d);
    endtask

    task automatic run_tests(output int out_checks, output int out_errors);
        int n, base, k;
        checks = 0;
        errors = 0;
        k      = 0;

        // 1. Reset
        rst_n = 1'b0; enable = 1'b0; div_sel = 2'b00;
        repeat (3) @(posedge clk);
        #1;
        check_eq("reset: locked", locked, 0);
        check_eq("reset: sys_clk", sys_clk, 0);
        rst_n = 1'b1;

        // 2. Sem enable: nada acontece
        repeat (40) @(posedge clk);
        #1;
        check_eq("sem enable: locked", locked, 0);
        check_eq("sem enable: sys_clk", sys_clk, 0);
        base = sys_edges;
        repeat (40) @(posedge clk);
        #1;
        check_eq("sem enable: sem flancos", sys_edges, base);

        // 3. Primeiro lock, /1
        k++;
        enable_and_check("div /1", 2'd0, k);
        check_freq("div /1", 2'd0);
        check_eq("locked estavel", locked, 1);

        // 4. Reconfigura para /2, /4, /8 e volta a /1 (cada uma reinicia o lock)
        for (int d = 1; d <= 3; d++) begin
            @(posedge clk); #1;
            div_sel = d[1:0];
            @(posedge clk); #1;               // E0: amostra a nova configuracao
            check_eq($sformatf("reconfig /%0d: locked cai", 1 << d), locked, 0);
            base = sys_edges;
            k++;
            count_to_lock(n);
            check_eq($sformatf("reconfig /%0d: latencia", 1 << d), n, exp_tgt(k));
            check_eq($sformatf("reconfig /%0d: sys_clk parado ate o lock", 1 << d), sys_edges, base);
            check_freq($sformatf("div /%0d", 1 << d), d[1:0]);
        end
        @(posedge clk); #1;
        div_sel = 2'd0;
        @(posedge clk); #1;
        check_eq("reconfig /1: locked cai", locked, 0);
        k++;
        count_to_lock(n);
        check_eq("reconfig /1: latencia", n, exp_tgt(k));
        check_freq("div /1 de volta", 2'd0);

        // 5. Disable: locked cai e sys_clk para
        @(posedge clk); #1;
        enable = 1'b0;
        @(posedge clk); #1;
        check_eq("disable: locked cai", locked, 0);
        repeat (2) @(posedge clk);
        #1;
        base = sys_edges;
        check_eq("disable: sys_clk em 0", sys_clk, 0);
        repeat (40) @(posedge clk);
        #1;
        check_eq("disable: sem flancos", sys_edges, base);

        // 6. Enable curto demais: nao trava (e consome um valor do LFSR)
        @(posedge clk); #1;
        enable = 1'b1; div_sel = 2'd1;
        k++;
        repeat (3) @(posedge clk);
        #1;
        check_eq("enable curto: ainda sem lock", locked, 0);
        enable = 1'b0;
        repeat (LOCK_MAX + 5) @(posedge clk);
        #1;
        check_eq("enable curto: nunca travou", locked, 0);

        // 7. Reabilita depois do enable curto: proximo valor da sequencia
        k++;
        enable_and_check("reabilita /2", 2'd1, k);
        check_freq("reabilita /2", 2'd1);

        // 8. Reset assincrono com o PLL travado: locked cai na hora
        #3;
        rst_n = 1'b0;
        #1;
        check_eq("reset assincrono: locked", locked, 0);
        enable = 1'b0; div_sel = 2'd0;
        repeat (3) @(posedge clk);
        #1;
        check_eq("reset: sys_clk em 0", sys_clk, 0);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);

        // 9. Reprodutibilidade: depois do reset, o primeiro lock repete a primeira latencia
        k = 1;
        enable_and_check("reproducao", 2'd0, k);
        check_freq("reproducao /1", 2'd0);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de minisoc_pll_mock passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks de minisoc_pll_mock", e, c);
            $finish;
        end
    end

    // Watchdog (so no modo isolado; o topo tem o seu)
    initial begin
        if (STANDALONE) begin
            #5ms;
            $display("FAIL: watchdog em tb_minisoc_pll_mock");
            $finish;
        end
    end

endmodule
