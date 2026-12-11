// minisoc_memory.sv
// Memoria compartilhada do MiniSoC: 1024 palavras de 32 bits, porta unica, leitura e
// escrita sincronas, SEM reset (o conteudo nao e inicializado).
//
// Posse (ownership): `mem_sel_aes` escolhe quem usa a porta unica.
//   mem_sel_aes = 1 : o engine AES (en, we, addr, wdata)
//   mem_sel_aes = 0 : a interface MEMORY DATA (ext_*)
// A troca de dono so e segura com o engine ocioso (BUSY = 0). A saida de leitura do dono
// que nao esta com a porta vale 0.
//
// `clk` e o clock EFETIVO da memoria. A selecao glitch-free entre mem_clk e sys_clk
// (microarquitetura 4.3) fica no minisoc_top (Semana 7); aqui a memoria so recebe o clock
// ja selecionado.
//
// Comportamento (premissas A2 em docs/architecture/aes_engine_memoria_v1.0.md):
//   - leitura sincrona: o dado do endereco pedido na borda N aparece em rdata depois da borda N;
//   - leitura e escrita no mesmo endereco e ciclo: a leitura devolve o valor ANTIGO (read-first).

module minisoc_memory (
    input  logic        clk,
    input  logic        mem_sel_aes,

    // interface MEMORY DATA (dono quando mem_sel_aes = 0)
    input  logic        ext_en,
    input  logic        ext_we,
    input  logic [9:0]  ext_addr,
    input  logic [31:0] ext_wdata,
    output logic [31:0] ext_rdata,

    // engine AES (dono quando mem_sel_aes = 1)
    input  logic        aes_en,
    input  logic        aes_we,
    input  logic [9:0]  aes_addr,
    input  logic [31:0] aes_wdata,
    output logic [31:0] aes_rdata
);

    logic [31:0] mem [0:1023];

    logic        en, we;
    logic [9:0]  addr;
    logic [31:0] wdata;
    logic [31:0] rdata_q;

    always_comb begin
        if (mem_sel_aes) begin
            en = aes_en;  we = aes_we;  addr = aes_addr;  wdata = aes_wdata;
        end else begin
            en = ext_en;  we = ext_we;  addr = ext_addr;  wdata = ext_wdata;
        end
    end

    always_ff @(posedge clk) begin
        if (en) begin
            if (we) mem[addr] <= wdata;
            rdata_q <= mem[addr];            // read-first
        end
    end

    assign aes_rdata = mem_sel_aes ? rdata_q : 32'h0;
    assign ext_rdata = mem_sel_aes ? 32'h0   : rdata_q;

endmodule
