// tb_minisoc_aes_modes.sv
// Testbench modular dos modos de operacao do minisoc_aes_top (Semana 6), com a memoria real.
// Verifica ECB, CBC e CTR, em cifra e decifra, com 1, 2 e 256 blocos:
//   1. vetores publicados do NIST SP 800-38A (4 blocos; tambem com 1 e 2 blocos), bloco a bloco;
//   2. 21 casos pseudoaleatorios cujos resumos (primeiro, ultimo, XOR e soma dos blocos de saida)
//      vem do modelo Python (scripts/gen_aes_modes_vectors.py), incluindo CTR com carry no
//      contador de 128 bits;
//   3. ida e volta (cifra e depois decifra sobre a mesma memoria) em cada modo;
//   4. blocos alem de NUM_BLOCKS ficam intactos.
// Pode rodar isolado (STANDALONE = 1) ou instanciado em tb_minisoc_w06 (STANDALONE = 0).

`timescale 1ns/1ps

module tb_minisoc_aes_modes #(
    parameter bit STANDALONE = 1'b1
);

    `include "minisoc_aes_env.svh"

    localparam logic [2:0] MODE_ECB = 3'd0;
    localparam logic [2:0] MODE_CBC = 3'd1;
    localparam logic [2:0] MODE_CTR = 3'd5;

    localparam int NCASES = 21;

    // vetores do NIST SP 800-38A
    logic [127:0] nist_key, nist_iv, nist_ctr0;
    logic [127:0] nist_pt [0:3], nist_ecb [0:3], nist_cbc [0:3], nist_ctr [0:3];

    // resumos gerados pelo modelo Python
    int           case_id    [0:NCASES-1];
    logic [2:0]   case_mode  [0:NCASES-1];
    logic         case_dec   [0:NCASES-1];
    int           case_n     [0:NCASES-1];
    logic         case_ovr_valid [0:NCASES-1];
    logic [127:0] case_ovr_ctr   [0:NCASES-1];
    logic [127:0] case_first [0:NCASES-1];
    logic [127:0] case_last  [0:NCASES-1];
    logic [127:0] case_xor   [0:NCASES-1];
    logic [127:0] case_sum   [0:NCASES-1];

    task automatic load_vectors();
        `include "minisoc_aes_nist_vectors.svh"
        `include "minisoc_aes_modes_vectors.svh"
    endtask

    function automatic string mode_name(input logic [2:0] m);
        case (m)
            MODE_ECB: return "ECB";
            MODE_CBC: return "CBC";
            MODE_CTR: return "CTR";
            default:  return "???";
        endcase
    endfunction

    // NIST: carrega a entrada, roda n blocos e confere bloco a bloco; blocos n..3 ficam intactos
    task automatic nist_case(input logic [2:0] m, input logic d, input int n);
        logic [127:0] in_blk [0:3];
        logic [127:0] exp_blk [0:3];
        logic [127:0] got;
        int cyc;
        string tag;
        for (int i = 0; i < 4; i++) begin
            case (m)
                MODE_ECB: begin in_blk[i] = d ? nist_ecb[i] : nist_pt[i]; exp_blk[i] = d ? nist_pt[i] : nist_ecb[i]; end
                MODE_CBC: begin in_blk[i] = d ? nist_cbc[i] : nist_pt[i]; exp_blk[i] = d ? nist_pt[i] : nist_cbc[i]; end
                default:  begin in_blk[i] = d ? nist_ctr[i] : nist_pt[i]; exp_blk[i] = d ? nist_pt[i] : nist_ctr[i]; end
            endcase
            load_block(i, in_blk[i]);
        end
        configure(m, d, nist_key, nist_iv, nist_ctr0, n);
        run_engine(cyc);
        for (int i = 0; i < 4; i++) begin
            read_block(i, got);
            tag = $sformatf("NIST %s %s n=%0d bloco %0d", mode_name(m), d ? "dec" : "enc", n, i);
            check_eq(tag, got, (i < n) ? exp_blk[i] : in_blk[i]);
        end
        check_eq($sformatf("NIST %s %s n=%0d done", mode_name(m), d ? "dec" : "enc", n), done, 1);
        check_eq($sformatf("NIST %s %s n=%0d error", mode_name(m), d ? "dec" : "enc", n), error, 0);
        check_eq($sformatf("NIST %s %s n=%0d blocks_done", mode_name(m), d ? "dec" : "enc", n), blocks_done, n);
    endtask

    // caso pseudoaleatorio: gera a entrada, roda e compara o resumo com o do Python
    task automatic rand_case(input int k);
        logic [127:0] kk, ii, cc, b, f, l, x, s;
        int cyc;
        string tag;
        tag = $sformatf("caso %0d %s %s n=%0d", case_id[k], mode_name(case_mode[k]), case_dec[k] ? "dec" : "enc", case_n[k]);
        sm_seed(64'(case_id[k]));
        sm_blk(kk);
        sm_blk(ii);
        sm_blk(cc);
        if (case_ovr_valid[k]) cc = case_ovr_ctr[k];
        for (int i = 0; i < case_n[k]; i++) begin
            sm_blk(b);
            load_block(i, b);
        end
        configure(case_mode[k], case_dec[k], kk, ii, cc, case_n[k]);
        run_engine(cyc);
        digest_mem(case_n[k], f, l, x, s);
        check_eq({tag, " primeiro bloco"}, f, case_first[k]);
        check_eq({tag, " ultimo bloco"}, l, case_last[k]);
        check_eq({tag, " XOR"}, x, case_xor[k]);
        check_eq({tag, " soma"}, s, case_sum[k]);
        check_eq({tag, " blocks_done"}, blocks_done, case_n[k]);
        check_eq({tag, " done"}, done, 1);
        if (case_n[k] == 256)
            $display("INFO: %s levou %0d ciclos (%0d por bloco)", tag, cyc, cyc / 256);
    endtask

    // ida e volta: cifra n blocos e decifra o resultado, que deve voltar ao original
    task automatic roundtrip(input logic [2:0] m, input int n);
        logic [127:0] kk, ii, cc, b, orig [0:15], got;
        int cyc;
        sm_seed(64'(1000 + m));
        sm_blk(kk); sm_blk(ii); sm_blk(cc);
        for (int i = 0; i < n; i++) begin
            sm_blk(b);
            orig[i] = b;
            load_block(i, b);
        end
        configure(m, 1'b0, kk, ii, cc, n);
        run_engine(cyc);
        read_block(0, got);
        checks++;
        if (got === orig[0]) begin
            errors++;
            $display("FAIL [roundtrip %s]: a cifra nao alterou o bloco 0", mode_name(m));
        end
        configure(m, (m == MODE_CTR) ? 1'b1 : 1'b1, kk, ii, cc, n);   // CTR: decifrar = cifrar de novo
        run_engine(cyc);
        for (int i = 0; i < n; i++) begin
            read_block(i, got);
            check_eq($sformatf("roundtrip %s bloco %0d", mode_name(m), i), got, orig[i]);
        end
    endtask

    task automatic run_tests(output int out_checks, output int out_errors);
        checks = 0;
        errors = 0;
        load_vectors();
        env_reset();

        // 1. NIST SP 800-38A: 4, 2 e 1 blocos, em cada modo e direcao
        for (int mi = 0; mi < 3; mi++) begin
            logic [2:0] m;
            m = (mi == 0) ? MODE_ECB : (mi == 1) ? MODE_CBC : MODE_CTR;
            for (int d = 0; d < 2; d++) begin
                nist_case(m, d[0], 4);
                nist_case(m, d[0], 2);
                nist_case(m, d[0], 1);
            end
        end

        // 2. Casos pseudoaleatorios com resumo do Python (1, 2 e 256 blocos + carry do contador)
        for (int k = 0; k < NCASES; k++)
            rand_case(k);

        // 3. Ida e volta
        roundtrip(MODE_ECB, 8);
        roundtrip(MODE_CBC, 8);
        roundtrip(MODE_CTR, 8);

        out_checks = checks;
        out_errors = errors;
    endtask

    initial begin
        if (STANDALONE) begin
            int c, e;
            run_tests(c, e);
            if (e == 0)
                $display("PASS: %0d checks de minisoc_aes_top (modos ECB, CBC e CTR) passaram", c);
            else
                $display("FAIL: %0d erro(s) em %0d checks de minisoc_aes_top (modos)", e, c);
            $finish;
        end
    end

    initial begin
        if (STANDALONE) begin
            #200ms;
            $display("FAIL: watchdog em tb_minisoc_aes_modes");
            $finish;
        end
    end

endmodule
