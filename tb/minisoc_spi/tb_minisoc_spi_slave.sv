// tb_minisoc_spi_slave.sv
// Testbench modular do minisoc_spi_slave (Semana 5), dominio spi_sclk isolado.
// Alinhado ao Block Guide v1.0.0 Secao 5.2:
//   {RWb[39], ADDR[38:33], RSV[32], DATA[31:0]} com RWb=0 escrita, RWb=1 leitura.

`timescale 1ns/1ps

module tb_minisoc_spi_slave #(
    parameter bit STANDALONE = 1'b1
);

    import minisoc_regs_pkg::*;

    localparam int SCLK_HALF_NS = 20;

    logic        rst_n    = 1'b0;
    logic        spi_sclk = 1'b0;
    logic        spi_cs_n = 1'b1;
    logic        spi_mosi = 1'b0;
    logic        spi_miso;
    logic [31:0] rd_data  = 32'h0;

    logic        req_tgl;
    logic        req_we;
    logic [5:0]  req_addr;
    logic [31:0] req_wdata;

    minisoc_spi_slave u_dut (
        .rst_n     (rst_n),
        .spi_sclk  (spi_sclk),
        .spi_cs_n  (spi_cs_n),
        .spi_mosi  (spi_mosi),
        .spi_miso  (spi_miso),
        .rd_data   (rd_data),
        .req_tgl   (req_tgl),
        .req_we    (req_we),
        .req_addr  (req_addr),
        .req_wdata (req_wdata)
    );

    `include "minisoc_spi_bfm.svh"

    int checks = 0;
    int errors = 0;

    task automatic check_eq(input string tag, input logic [127:0] got, input logic [127:0] exp);
        checks++;
        if (got !== exp) begin
            errors++;
            $display("FAIL [spi_slave %s]: obtido %0h, esperado %0h", tag, got, exp);
        end
    endtask

    int tgl_cnt = 0;
    always @(req_tgl) tgl_cnt++;

    // Envia um frame de 40 bits {~we_i, a[5:0], 1'b0, d[31:0]} e confere o commit esperado
    task automatic frame(input string tag, input logic we_i, input logic [5:0] a,
                         input logic [31:0] d, input logic [31:0] rd_i, input bit expect_req);
        logic [47:0] rx;
        int          t0;
        logic        rwb;

        rwb     = ~we_i;
        rd_data = rd_i;
        t0      = tgl_cnt;
        spi_xfer({8'h00, rwb, a, 1'b0, d}, 40, rx);

        if (expect_req) begin
            check_eq({tag, ": toggle"}, tgl_cnt, t0 + 1);
            check_eq({tag, ": req_we"}, req_we, we_i);
            check_eq({tag, ": addr"}, req_addr, a);
            check_eq({tag, ": wdata"}, req_wdata, d);
        end else begin
            check_eq({tag, ": sem toggle"}, tgl_cnt, t0);
        end

        if (we_i) begin
            check_eq({tag, ": miso zerado em escrita"}, rx[39:0], 40'h0);
        end else begin
            check_eq({tag, ": miso zerado na fase de comando"}, rx[39:32], 8'h0);
            check_eq({tag, ": miso = rd_data na fase de dados"}, rx[31:0], rd_i);
        end
    endtask

    task automatic run_tests(output int out_checks, output int out_errors);
        logic [47:0] rx;
        int          t0;
        checks = 0;
        errors = 0;

        // 1. Reset
        rst_n = 1'b0;
        #(4 * SCLK_HALF_NS);
        check_eq("reset: req_tgl", req_tgl, 0);
        check_eq("reset: req_we", req_we, 0);
        check_eq("reset: req_addr", req_addr, 0);
        check_eq("reset: req_wdata", req_wdata, 0);
        check_eq("reset: miso", spi_miso, 0);
        rst_n = 1'b1;
        #(4 * SCLK_HALF_NS);

        // 2. Escrita simples (RWb=0)
        frame("escrita KEY0", 1'b1, ADDR_KEY0, 32'hDEAD_BEEF, 32'h0, 1'b1);

        // 3. Leitura (RWb=1): pede STATUS; o miso ja devolve o rd_data corrente
        frame("leitura pedido", 1'b0, ADDR_AES_STATUS, 32'h1234_5678, 32'hCAFE_F00D, 1'b1);

        // 4. NOP: devolve o rd_data e nao gera requisicao
        frame("NOP", 1'b0, ADDR_NOP, 32'h0, 32'hCAFE_F00D, 1'b0);

        // 5. Escrita no endereco NOP tambem nao gera requisicao
        frame("escrita NOP", 1'b1, ADDR_NOP, 32'hFFFF_FFFF, 32'h0, 1'b0);

        // 6. Frame interrompido (39 bits) e descartado; o seguinte funciona
        t0 = tgl_cnt;
        spi_xfer({8'h00, 1'b0, ADDR_KEY1, 1'b0, 32'h1111_1111}, 39, rx);
        check_eq("39 bits: sem toggle", tgl_cnt, t0);
        check_eq("39 bits: addr inalterado", req_addr, ADDR_NOP);
        frame("apos frame interrompido", 1'b1, ADDR_KEY2, 32'h2222_2222, 32'h0, 1'b1);

        // 7. Frame curto (8 bits so de comando) e descartado
        t0 = tgl_cnt;
        spi_xfer({8'h00, 40'h0}, 8, rx);
        check_eq("8 bits: sem toggle", tgl_cnt, t0);
        frame("apos frame curto", 1'b1, ADDR_KEY3, 32'h3333_3333, 32'h0, 1'b1);

        // 8. Clocks extras depois do bit 40: um unico commit, hold preservado
        t0 = tgl_cnt;
        spi_xfer({2'b00, 1'b0, ADDR_IV0, 1'b0, 32'hAAAA_5555, 6'b110000}, 46, rx);
        check_eq("46 bits: um toggle", tgl_cnt, t0 + 1);
        check_eq("46 bits: addr", req_addr, ADDR_IV0);
        check_eq("46 bits: wdata", req_wdata, 32'hAAAA_5555);

        // 9. Dois frames de leitura seguidos: cada um devolve o rd_data do momento
        frame("leitura A", 1'b0, ADDR_KEY0, 32'h0, 32'h0000_0001, 1'b1);
        frame("leitura B", 1'b0, ADDR_KEY1, 32'h0, 32'h8000_0000, 1'b1);
        frame("leitura C", 1'b0, ADDR_KEY2, 32'h0, 32'hFFFF_FFFF, 1'b1);
        frame("leitura D", 1'b0, ADDR_KEY3, 32'h0, 32'h0000_0000, 1'b1);

        // 10. Bateria aleatoria (nunca o endereco NOP)
        for (int i = 0; i < 40; i++) begin
            logic        w;
            logic [5:0]  a;
            logic [31:0] d, rv;
            w  = $urandom_range(0, 1);
            a  = 6'($urandom_range(0, 62));
            if (a == ADDR_NOP) a = 6'h00;
            d  = $urandom;
            rv = $urandom;
            frame($sformatf("aleatorio %0d", i), w, a, d, rv, 1'b1);
        end

        // 11. Frame depois de reset no meio de um frame: o reset limpa a contagem
        t0 = tgl_cnt;
        spi_cs_n = 1'b0;
        #(SCLK_HALF_NS);
        for (int i = 0; i < 10; i++) begin
            spi_mosi = 1'b1; #(SCLK_HALF_NS); spi_sclk = 1'b1; #(SCLK_HALF_NS); spi_sclk = 1'b0;
        end
        rst_n = 1'b0;
        #(2 * SCLK_HALF_NS);
        check_eq("reset no meio: req_tgl", req_tgl, 0);
        check_eq("reset no meio: hold zerado", {req_we, req_addr, req_wdata}, 0);
        rst_n = 1'b1;
        spi_cs_n = 1'b1; spi_mosi = 1'b0;
        #(4 * SCLK_HALF_NS);
        t0 = tgl_cnt;
        frame("apos reset no meio", 1'b1, ADDR_NUM_BLOCKS, 32'h0000_0100, 32'h0, 1'b1);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de minisoc_spi_slave passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks de minisoc_spi_slave", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #20ms;
            $display("FAIL: watchdog em tb_minisoc_spi_slave");
            $finish;
        end
    end

endmodule
