// minisoc_aes_top.sv
// Engine AES-128 do MiniSoC (dominio sys_clk): FSM + modos ECB, CBC e CTR, cifra e decifra,
// sobre blocos guardados na memoria compartilhada, com escrita in-place.
//
// Fluxo de um START valido:
//   IDLE -> CHECK -> KEYEXP -> [ RD -> DPSTART -> DPWAIT -> POST -> WR ] x NUM_BLOCKS -> DONE -> IDLE
//   configuracao invalida: CHECK -> ERR -> IDLE
//
// Memoria: o bloco i ocupa as palavras 4*i a 4*i+3 (palavra 0 = bits [127:96]).
// NUM_BLOCKS vai de 1 a 256 e cobre as 1024 palavras. Leitura sincrona com 1 ciclo de latencia.
//
// Interface de comando (dominio sys_clk; a travessia clk -> sys_clk e feita no minisoc_top):
//   - start: pulso de um ciclo. So e aceito em IDLE; com BUSY = 1 e ignorado.
//   - key, iv, counter, mode, decrypt, num_blocks sao CAPTURADOS no ciclo do START aceito.
//     Mudancas depois disso nao afetam a operacao em curso.
// Status:
//   - busy: 1 de um START aceito ate o fim (DONE ou ERROR).
//   - done: sobe no fim de uma execucao valida; fica em 1 ate o proximo START aceito.
//   - error: configuracao invalida (NUM_BLOCKS fora de 1..256 ou modo nao suportado);
//            fica em 1 ate o proximo START aceito. Nada e lido ou escrito na memoria.
//   - blocks_done: blocos ja escritos na execucao atual (0 a 256), zerado no START aceito.
//   - blocks_done_gray: o mesmo contador em codigo Gray, pronto para atravessar sys_clk -> clk.
//
// Modos (codigos de AES_CONTROL[4:2], premissa P9):
//   0 ECB   1 CBC   5 CTR            -> suportados
//   2 PCBC  3 CFB   4 OFB            -> Semana 10 (aqui: ERROR, limitacao conhecida)
//   6 e 7                            -> reservados (ERROR)
//   CTR: C_i = P_i XOR E(counter_i); counter_0 = COUNTER; +1 por bloco, 128 bits, modulo 2^128;
//        o bit DECRYPT e ignorado (CTR so usa a cifra).
//   CBC: C_0 = IV; na decifra, o C_i e guardado antes de ser sobrescrito (e o C_(i-1) do proximo).

module minisoc_aes_top (
    input  logic         clk,             // sys_clk
    input  logic         rst_n,           // assincrono, ativo em baixo (release sincrono no top, Semana 7)

    // comando e configuracao
    input  logic         start,
    input  logic [127:0] key,
    input  logic [127:0] iv,
    input  logic [127:0] counter,
    input  logic [2:0]   mode,
    input  logic         decrypt,
    input  logic [8:0]   num_blocks,

    // status
    output logic         busy,
    output logic         done,
    output logic         error,
    output logic [8:0]   blocks_done,
    output logic [8:0]   blocks_done_gray,

    // porta da memoria (lado do engine)
    output logic         mem_en,
    output logic         mem_we,
    output logic [9:0]   mem_addr,
    output logic [31:0]  mem_wdata,
    input  logic [31:0]  mem_rdata
);

    // Codigos de modo (devem coincidir com minisoc_regs_pkg::MODE_*)
    localparam logic [2:0] MODE_ECB = 3'd0;
    localparam logic [2:0] MODE_CBC = 3'd1;
    localparam logic [2:0] MODE_CTR = 3'd5;

    typedef enum logic [3:0] {
        S_IDLE, //prepar para START
        S_CHECK, // prepara para expansao de chave ou erro de configuracao
        S_ERR, //erro de configuração
        S_KEYEXP,  // prepara para expansao de chave (aguarda o datapath)
        S_RD, // leitura do bloco da memoria
        S_DPSTART, //processamento do bloco (start do datapath)
        S_DPWAIT, //processamento do bloco (aguarda o datapath)
        S_POST, //processamento do bloco (modo, contador, prev)
        S_WR, //escrita do bloco na memoria
        S_DONE //conclusão da execução
    } state_t;

    state_t state;

    // configuracao capturada
    logic [127:0] key_q, iv_q, ctr_q;
    logic [2:0]   mode_q;
    logic         dec_q;
    logic [8:0]   nblk_q;

    // controle de bloco
    logic [7:0]   blk_idx;
    logic [2:0]   rcnt;
    logic [1:0]   wcnt;
    logic [127:0] blk_in_q;    // bloco lido (entrada)
    logic [127:0] prev_q;      // C_(i-1) para CBC
    logic [127:0] res_q;       // resultado a escrever
    logic         done_q, error_q;

    // expansao de chave e datapath
    logic         ke_start, ke_busy, ke_done;
    logic [3:0]   round_idx;
    logic [127:0] round_key;
    logic         dp_start, dp_decrypt, dp_busy, dp_done;
    logic [127:0] dp_din, dp_out;

    minisoc_aes_key_exp u_key_exp (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (ke_start),
        .key_in    (key_q),
        .round_idx (round_idx),
        .round_key (round_key),
        .busy      (ke_busy),
        .done      (ke_done)
    );

    minisoc_aes_dp u_dp (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (dp_start),
        .decrypt   (dp_decrypt),
        .block_in  (dp_din),
        .round_key (round_key),
        .round_idx (round_idx),
        .block_out (dp_out),
        .busy      (dp_busy),
        .done      (dp_done)
    );

    // ---------------------------------------------------------------
    // Validacao da configuracao
    // ---------------------------------------------------------------
    logic cfg_ok;
    always_comb begin
        cfg_ok = (nblk_q >= 9'd1) && (nblk_q <= 9'd256) &&
                 (mode_q == MODE_ECB || mode_q == MODE_CBC || mode_q == MODE_CTR);
    end

    // ---------------------------------------------------------------
    // Entrada do datapath, por modo
    // ---------------------------------------------------------------
    always_comb begin
        dp_decrypt = dec_q && (mode_q != MODE_CTR);
        case (mode_q)
            MODE_CTR: dp_din = ctr_q;
            MODE_CBC: dp_din = dec_q ? blk_in_q : (blk_in_q ^ prev_q);
            default:  dp_din = blk_in_q;                         // ECB
        endcase
    end

    assign ke_start = (state == S_CHECK) && cfg_ok;
    assign dp_start = (state == S_DPSTART);

    // ---------------------------------------------------------------
    // Porta da memoria
    // ---------------------------------------------------------------
    always_comb begin
        mem_en    = 1'b0;
        mem_we    = 1'b0;
        mem_addr  = {blk_idx, 2'b00};
        mem_wdata = 32'h0;
        if (state == S_RD) begin
            mem_en   = (rcnt <= 3'd3);
            mem_addr = {blk_idx, rcnt[1:0]};
        end else if (state == S_WR) begin
            mem_en    = 1'b1;
            mem_we    = 1'b1;
            mem_addr  = {blk_idx, wcnt};
            mem_wdata = res_q[127 - 32*wcnt -: 32];
        end
    end

    // ---------------------------------------------------------------
    // Resultado do bloco (pos-processamento por modo)
    // ---------------------------------------------------------------
    logic [127:0] res_nxt;
    always_comb begin
        case (mode_q)
            MODE_CTR: res_nxt = blk_in_q ^ dp_out;
            MODE_CBC: res_nxt = dec_q ? (dp_out ^ prev_q) : dp_out;
            default:  res_nxt = dp_out;                          // ECB
        endcase
    end

    logic last_blk;
    assign last_blk = ({1'b0, blk_idx} + 9'd1) == nblk_q;

    // ---------------------------------------------------------------
    // FSM
    // ---------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= S_IDLE;
            key_q       <= 128'h0;
            iv_q        <= 128'h0;
            ctr_q       <= 128'h0;
            mode_q      <= 3'h0;
            dec_q       <= 1'b0;
            nblk_q      <= 9'h0;
            blk_idx     <= 8'h0;
            rcnt        <= 3'h0;
            wcnt        <= 2'h0;
            blk_in_q    <= 128'h0;
            prev_q      <= 128'h0;
            res_q       <= 128'h0;
            done_q      <= 1'b0;
            error_q     <= 1'b0;
            blocks_done <= 9'h0;
        end else begin
            case (state)
                S_IDLE: begin
                    if (start) begin                  // START aceito: captura a configuracao
                        key_q       <= key;
                        iv_q        <= iv;
                        ctr_q       <= counter;
                        mode_q      <= mode;
                        dec_q       <= decrypt;
                        nblk_q      <= num_blocks;
                        prev_q      <= iv;            // C_0 = IV
                        blk_idx     <= 8'h0;
                        blocks_done <= 9'h0;
                        done_q      <= 1'b0;
                        error_q     <= 1'b0;
                        state       <= S_CHECK;
                    end
                end

                S_CHECK: state <= cfg_ok ? S_KEYEXP : S_ERR;

                S_ERR: begin
                    error_q <= 1'b1;
                    state   <= S_IDLE;
                end

                S_KEYEXP: begin
                    if (ke_done) begin
                        rcnt  <= 3'd0;
                        state <= S_RD;
                    end
                end

                S_RD: begin                           // 4 enderecos + 1 ciclo de captura
                    if (rcnt >= 3'd1)
                        blk_in_q <= {blk_in_q[95:0], mem_rdata};
                    if (rcnt == 3'd4) begin
                        rcnt  <= 3'd0;
                        state <= S_DPSTART;
                    end else begin
                        rcnt <= rcnt + 3'd1;
                    end
                end

                S_DPSTART: state <= S_DPWAIT;

                S_DPWAIT: begin
                    if (dp_done) state <= S_POST;
                end

                S_POST: begin
                    res_q <= res_nxt;
                    case (mode_q)
                        MODE_CBC: prev_q <= dec_q ? blk_in_q : dp_out;   // guarda C_i
                        MODE_CTR: ctr_q  <= ctr_q + 128'd1;
                        default: ;
                    endcase
                    wcnt  <= 2'd0;
                    state <= S_WR;
                end

                S_WR: begin
                    if (wcnt == 2'd3) begin
                        blocks_done <= blocks_done + 9'd1;
                        if (last_blk) begin
                            state <= S_DONE;
                        end else begin
                            blk_idx <= blk_idx + 8'd1;
                            rcnt    <= 3'd0;
                            state   <= S_RD;
                        end
                    end else begin
                        wcnt <= wcnt + 2'd1;
                    end
                end

                S_DONE: begin
                    done_q <= 1'b1;
                    state  <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    assign busy             = (state != S_IDLE);
    assign done             = done_q;
    assign error            = error_q;
    assign blocks_done_gray = blocks_done ^ (blocks_done >> 1);

    // sinais nao usados na v1.0 (mantidos para depuracao)
    logic unused;
    assign unused = &{1'b0, ke_busy, dp_busy, iv_q};

endmodule
