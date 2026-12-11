// tb_minisoc_w06.sv
// Testbench integrador (hierarquico) da Semana 6.
// Instancia os testbenches unitarios em hierarquias separadas (facilitando o debug de ondas no
// Verdi) e roda a bateria completa em sequencia:
//   1. u_tb_mem    -> minisoc_memory
//   2. u_tb_modes  -> minisoc_aes_top: ECB, CBC e CTR (NIST, casos do modelo Python, ida e volta)
//   3. u_tb_ctrl   -> minisoc_aes_top: FSM, status, erros, START ignorado, captura de configuracao
//   4. u_tb_sys    -> minisoc_spi_regbank + minisoc_aes_top + minisoc_memory pela reg-if

`timescale 1ns/1ps

module tb_minisoc_w06;

    int mem_checks,   mem_errors;
    int modes_checks, modes_errors;
    int ctrl_checks,  ctrl_errors;
    int sys_checks,   sys_errors;
    int total_checks, total_errors;

    // Instancias modulares dos testbenches (STANDALONE = 0)
    tb_minisoc_memory    #(.STANDALONE(1'b0)) u_tb_mem   ();
    tb_minisoc_aes_modes #(.STANDALONE(1'b0)) u_tb_modes ();
    tb_minisoc_aes_ctrl  #(.STANDALONE(1'b0)) u_tb_ctrl  ();
    tb_minisoc_aes_sys   #(.STANDALONE(1'b0)) u_tb_sys   ();

    initial begin
        $display("=== [1/4] Executando u_tb_mem (Memoria compartilhada) ===");
        u_tb_mem.run_tests(mem_checks, mem_errors);
        $display("    -> %0d checks, %0d erros", mem_checks, mem_errors);

        $display("=== [2/4] Executando u_tb_modes (Engine AES: ECB, CBC e CTR) ===");
        u_tb_modes.run_tests(modes_checks, modes_errors);
        $display("    -> %0d checks, %0d erros", modes_checks, modes_errors);

        $display("=== [3/4] Executando u_tb_ctrl (Engine AES: FSM, status e erros) ===");
        u_tb_ctrl.run_tests(ctrl_checks, ctrl_errors);
        $display("    -> %0d checks, %0d erros", ctrl_checks, ctrl_errors);

        $display("=== [4/4] Executando u_tb_sys (Banco de registradores + engine + memoria) ===");
        u_tb_sys.run_tests(sys_checks, sys_errors);
        $display("    -> %0d checks, %0d erros", sys_checks, sys_errors);

        total_checks = mem_checks + modes_checks + ctrl_checks + sys_checks;
        total_errors = mem_errors + modes_errors + ctrl_errors + sys_errors;

        if (total_errors == 0)
            $display("PASS: %0d checks da Semana 6 (memoria + engine AES + integracao com registradores) passaram", total_checks);
        else
            $display("FAIL: %0d erro(s) em %0d checks da Semana 6", total_errors, total_checks);

        $finish;
    end

    // Watchdog global
    initial begin
        #500ms;
        $display("FAIL: watchdog em tb_minisoc_w06");
        $finish;
    end

endmodule
