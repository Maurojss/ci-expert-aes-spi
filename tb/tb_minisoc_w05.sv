// tb_minisoc_w05.sv
// Testbench integrador (hierarquico) da Semana 5.
// Instancia os testbenches unitarios em hierarquias separadas (facilitando o debug de
// ondas no Verdi) e roda a bateria completa em sequencia:
//   1. u_tb_pll        -> minisoc_pll_mock
//   2. u_tb_regbank    -> minisoc_spi_regbank (reg-if direta)
//   3. u_tb_spi_slave  -> minisoc_spi_slave (dominio spi_sclk isolado)
//   4. u_tb_spi_sys    -> minisoc_spi + minisoc_pll_mock, spi_sclk 4x mais lento que clk
//   5. u_tb_spi_sys_eq -> idem, com spi_sclk na mesma frequencia do clk (pior caso de CDC)
// Os testes de razao de frequencia estao nas duas instancias u_tb_spi_sys abaixo:
// SCLK_HALF_NS=20 (4:1) e SCLK_HALF_NS=5 (1:1). Nao ha injecao de mutantes automatizada neste TB.

`timescale 1ns/1ps

module tb_minisoc_w05;

    int pll_checks,  pll_errors;
    int rb_checks,   rb_errors;
    int sl_checks,   sl_errors;
    int sys_checks,  sys_errors;
    int eq_checks,   eq_errors;
    int total_checks, total_errors;

    // Instancias modulares dos testbenches (STANDALONE = 0)
    tb_minisoc_pll_mock   #(.STANDALONE(1'b0))                         u_tb_pll        ();
    tb_minisoc_regbank    #(.STANDALONE(1'b0))                         u_tb_regbank    ();
    tb_minisoc_spi_slave  #(.STANDALONE(1'b0))                         u_tb_spi_slave  ();
    // Variacao da frequencia: SCLK_HALF_NS=20 -> spi_sclk 4x mais lento que clk.
    tb_minisoc_spi_sys    #(.STANDALONE(1'b0), .SCLK_HALF_NS(20))      u_tb_spi_sys    ();
    // Pior caso de CDC testado: SCLK_HALF_NS=5 -> spi_sclk na mesma frequencia que clk.
    tb_minisoc_spi_sys    #(.STANDALONE(1'b0), .SCLK_HALF_NS(5))       u_tb_spi_sys_eq ();

    initial begin
        $display("=== [1/5] Executando u_tb_pll (PLL mock) ===");
        u_tb_pll.run_tests(pll_checks, pll_errors);
        $display("    -> %0d checks, %0d erros", pll_checks, pll_errors);

        $display("=== [2/5] Executando u_tb_regbank (Banco de registradores) ===");
        u_tb_regbank.run_tests(rb_checks, rb_errors);
        $display("    -> %0d checks, %0d erros", rb_checks, rb_errors);

        $display("=== [3/5] Executando u_tb_spi_slave (Escravo SPI, dominio spi_sclk) ===");
        u_tb_spi_slave.run_tests(sl_checks, sl_errors);
        $display("    -> %0d checks, %0d erros", sl_checks, sl_errors);

        $display("=== [4/5] Executando u_tb_spi_sys (SPI + registradores + PLL, sclk 4x mais lento) ===");
        u_tb_spi_sys.run_tests(sys_checks, sys_errors);
        $display("    -> %0d checks, %0d erros", sys_checks, sys_errors);

        $display("=== [5/5] Executando u_tb_spi_sys_eq (SPI + registradores + PLL, sclk = clk) ===");
        u_tb_spi_sys_eq.run_tests(eq_checks, eq_errors);
        $display("    -> %0d checks, %0d erros", eq_checks, eq_errors);

        total_checks = pll_checks + rb_checks + sl_checks + sys_checks + eq_checks;
        total_errors = pll_errors + rb_errors + sl_errors + sys_errors + eq_errors;

        if (total_errors == 0)
            $display("PASS: %0d checks da Semana 5 (pll + regbank + spi_slave + spi_sys integrados) passaram", total_checks);
        else
            $display("FAIL: %0d erro(s) em %0d checks da Semana 5", total_errors, total_checks);

        $finish;
    end

    // Watchdog global
    initial begin
        #200ms;
        $display("FAIL: watchdog em tb_minisoc_w05");
        $finish;
    end

endmodule
