// tb_minisoc_memory.sv
// Testbench modular do minisoc_memory (Semana 6): 1024 x 32, porta unica, sincrona, sem reset.
// Verifica: leitura e escrita de todos os 1024 enderecos sem aliasing, latencia de leitura de
// um ciclo, leitura-antes-da-escrita no mesmo endereco, escrita bloqueada com en = 0,
// ownership por mem_sel_aes (cada dono enxerga os dados do outro, o nao-dono e ignorado e
// le zero) e os enderecos de borda 0 e 1023.
// Pode rodar isolado (STANDALONE = 1) ou instanciado em tb_minisoc_w06 (STANDALONE = 0).

`timescale 1ns/1ps

module tb_minisoc_memory #(
    parameter bit STANDALONE = 1'b1
);

    logic         clk         = 1'b0;
    logic         mem_sel_aes = 1'b0;
    logic         ext_en = 1'b0, ext_we = 1'b0;
    logic [9:0]   ext_addr = 10'h0;
    logic [31:0]  ext_wdata = 32'h0, ext_rdata;
    logic         aes_en = 1'b0, aes_we = 1'b0;
    logic [9:0]   aes_addr = 10'h0;
    logic [31:0]  aes_wdata = 32'h0, aes_rdata;

    always #5 clk = ~clk;

    minisoc_memory u_dut (
        .clk         (clk),
        .mem_sel_aes (mem_sel_aes),
        .ext_en      (ext_en),
        .ext_we      (ext_we),
        .ext_addr    (ext_addr),
        .ext_wdata   (ext_wdata),
        .ext_rdata   (ext_rdata),
        .aes_en      (aes_en),
        .aes_we      (aes_we),
        .aes_addr    (aes_addr),
        .aes_wdata   (aes_wdata),
        .aes_rdata   (aes_rdata)
    );

    int checks = 0;
    int errors = 0;

    task automatic check_eq(input string tag, input logic [127:0] got, input logic [127:0] exp);
        checks++;
        if (got !== exp) begin
            errors++;
            $display("FAIL [memory %s]: obtido %0h, esperado %0h", tag, got, exp);
        end
    endtask

    // acessos pelo dono externo (mem_sel_aes = 0)
    task automatic ext_wr(input logic [9:0] a, input logic [31:0] d);
        @(posedge clk); #1;
        ext_en = 1'b1; ext_we = 1'b1; ext_addr = a; ext_wdata = d;
        @(posedge clk); #1;
        ext_en = 1'b0; ext_we = 1'b0;
    endtask

    task automatic ext_rd(input logic [9:0] a, output logic [31:0] d);
        @(posedge clk); #1;
        ext_en = 1'b1; ext_we = 1'b0; ext_addr = a;
        @(posedge clk); #1;
        ext_en = 1'b0;
        d = ext_rdata;
    endtask

    // acessos pelo engine AES (mem_sel_aes = 1)
    task automatic aes_wr(input logic [9:0] a, input logic [31:0] d);
        @(posedge clk); #1;
        aes_en = 1'b1; aes_we = 1'b1; aes_addr = a; aes_wdata = d;
        @(posedge clk); #1;
        aes_en = 1'b0; aes_we = 1'b0;
    endtask

    task automatic aes_rd(input logic [9:0] a, output logic [31:0] d);
        @(posedge clk); #1;
        aes_en = 1'b1; aes_we = 1'b0; aes_addr = a;
        @(posedge clk); #1;
        aes_en = 1'b0;
        d = aes_rdata;
    endtask

    function automatic logic [31:0] pat(input int a);
        return 32'hC0DE_0000 ^ (32'(a) * 32'h0001_0101) ^ {a[9:0], 22'h2A5A5A};
    endfunction

    task automatic run_tests(output int out_checks, output int out_errors);
        logic [31:0] d;
        checks = 0;
        errors = 0;

        // 1. Preenche os 1024 enderecos e le de volta (sem aliasing entre enderecos)
        mem_sel_aes = 1'b0;
        for (int a = 0; a < 1024; a++)
            ext_wr(10'(a), pat(a));
        for (int a = 0; a < 1024; a++) begin
            ext_rd(10'(a), d);
            check_eq($sformatf("endereco %0d", a), d, pat(a));
        end

        // 2. Bordas
        ext_wr(10'd0,    32'hDEAD_BEEF);
        ext_wr(10'd1023, 32'hCAFE_F00D);
        ext_rd(10'd0, d);    check_eq("endereco 0", d, 32'hDEAD_BEEF);
        ext_rd(10'd1023, d); check_eq("endereco 1023", d, 32'hCAFE_F00D);
        ext_rd(10'd1, d);    check_eq("endereco 1 intacto", d, pat(1));

        // 3. Latencia de leitura: o dado aparece em rdata depois da borda do pedido, nao antes
        ext_wr(10'd7, 32'h1111_1111);
        ext_wr(10'd8, 32'h2222_2222);
        @(posedge clk); #1;
        ext_en = 1'b1; ext_we = 1'b0; ext_addr = 10'd7;
        @(posedge clk); #1;
        check_eq("latencia: dado do endereco 7 apos 1 borda", ext_rdata, 32'h1111_1111);
        ext_addr = 10'd8;
        @(posedge clk); #1;
        check_eq("latencia: dado do endereco 8 apos 1 borda", ext_rdata, 32'h2222_2222);
        ext_en = 1'b0;

        // 4. en = 0 nao escreve e mantem rdata
        @(posedge clk); #1;
        ext_en = 1'b0; ext_we = 1'b1; ext_addr = 10'd7; ext_wdata = 32'hBAD0_BAD0;
        @(posedge clk); #1;
        ext_we = 1'b0;
        check_eq("en = 0: rdata mantido", ext_rdata, 32'h2222_2222);
        ext_rd(10'd7, d);
        check_eq("en = 0: nao escreveu", d, 32'h1111_1111);

        // 5. Leitura e escrita no mesmo endereco e ciclo: devolve o valor antigo (read-first)
        ext_wr(10'd9, 32'hAAAA_0001);          // valor "antigo"
        @(posedge clk); #1;
        ext_en = 1'b1; ext_we = 1'b1; ext_addr = 10'd9; ext_wdata = 32'hBBBB_0002;
        @(posedge clk); #1;
        ext_en = 1'b0; ext_we = 1'b0;
        check_eq("read-first: rdata = valor antigo", ext_rdata, 32'hAAAA_0001);
        ext_rd(10'd9, d);
        check_eq("read-first: memoria = valor novo", d, 32'hBBBB_0002);

        // 6. Ownership: o engine enxerga o que o externo escreveu e vice-versa
        mem_sel_aes = 1'b0;
        ext_wr(10'd100, 32'h1234_5678);
        mem_sel_aes = 1'b1;
        aes_rd(10'd100, d);
        check_eq("ownership: AES le o que o externo escreveu", d, 32'h1234_5678);
        aes_wr(10'd101, 32'h8765_4321);
        mem_sel_aes = 1'b0;
        ext_rd(10'd101, d);
        check_eq("ownership: externo le o que o AES escreveu", d, 32'h8765_4321);

        // 7. O nao-dono e ignorado: escrita com mem_sel_aes = 1 pelo lado externo nao grava
        mem_sel_aes = 1'b1;
        ext_wr(10'd102, 32'hDEAD_0102);        // externo nao e dono
        aes_rd(10'd102, d);
        check_eq("nao-dono ignorado: endereco 102 intacto", d, pat(102));
        // e vice-versa
        mem_sel_aes = 1'b0;
        aes_wr(10'd103, 32'hDEAD_0103);        // AES nao e dono
        ext_rd(10'd103, d);
        check_eq("nao-dono ignorado: endereco 103 intacto", d, pat(103));

        // 8. O nao-dono le zero
        mem_sel_aes = 1'b1;
        aes_rd(10'd100, d);
        check_eq("AES dono: AES ve o dado", d, 32'h1234_5678);
        check_eq("AES dono: externo ve zero", ext_rdata, 32'h0);
        mem_sel_aes = 1'b0;
        ext_rd(10'd100, d);
        check_eq("externo dono: externo ve o dado", d, 32'h1234_5678);
        check_eq("externo dono: AES ve zero", aes_rdata, 32'h0);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de minisoc_memory passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks de minisoc_memory", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #50ms;
            $display("FAIL: watchdog em tb_minisoc_memory");
            $finish;
        end
    end

endmodule
