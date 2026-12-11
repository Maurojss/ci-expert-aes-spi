// minisoc_aes_env.svh
// Ambiente compartilhado dos testbenches do engine AES (Semana 6): memoria + minisoc_aes_top,
// geracao de dados e tarefas de acesso. Incluir DENTRO do modulo do testbench.
//
// Um unico clock (clk) alimenta a memoria e o engine. A selecao glitch-free de clock da memoria
// e a travessia clk -> sys_clk ficam para o minisoc_top (Semana 7).
//
// Gerador de dados: SplitMix64, o mesmo de scripts/gen_aes_modes_vectors.py.

logic         clk   = 1'b0;
logic         rst_n = 1'b0;

// comando e configuracao do engine
logic         start      = 1'b0;
logic [127:0] key        = 128'h0;
logic [127:0] iv         = 128'h0;
logic [127:0] counter    = 128'h0;
logic [2:0]   mode       = 3'h0;
logic         decrypt    = 1'b0;
logic [8:0]   num_blocks = 9'h0;

// status
logic         busy, done, error;
logic [8:0]   blocks_done, blocks_done_gray;

// memoria
logic         mem_sel_aes = 1'b0;
logic         ext_en      = 1'b0, ext_we = 1'b0;
logic [9:0]   ext_addr    = 10'h0;
logic [31:0]  ext_wdata   = 32'h0;
logic [31:0]  ext_rdata;
logic         aes_en, aes_we;
logic [9:0]   aes_addr;
logic [31:0]  aes_wdata, aes_rdata;

always #5 clk = ~clk;

minisoc_memory u_mem (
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

minisoc_aes_top u_dut (
    .clk              (clk),
    .rst_n            (rst_n),
    .start            (start),
    .key              (key),
    .iv               (iv),
    .counter          (counter),
    .mode             (mode),
    .decrypt          (decrypt),
    .num_blocks       (num_blocks),
    .busy             (busy),
    .done             (done),
    .error            (error),
    .blocks_done      (blocks_done),
    .blocks_done_gray (blocks_done_gray),
    .mem_en           (aes_en),
    .mem_we           (aes_we),
    .mem_addr         (aes_addr),
    .mem_wdata        (aes_wdata),
    .mem_rdata        (aes_rdata)
);

// ---------------- verificacao ----------------
int checks = 0;
int errors = 0;

task automatic check_eq(input string tag, input logic [127:0] got, input logic [127:0] exp);
    checks++;
    if (got !== exp) begin
        errors++;
        $display("FAIL [%s]: obtido %0h, esperado %0h", tag, got, exp);
    end
endtask

// ---------------- gerador SplitMix64 ----------------
logic [63:0] sm_state = 64'h0;

task automatic sm_seed(input logic [63:0] s);
    sm_state = s;
endtask

task automatic sm_next(output logic [63:0] z);
    logic [63:0] t;
    sm_state = sm_state + 64'h9E3779B97F4A7C15;
    t = sm_state;
    t = (t ^ (t >> 30)) * 64'hBF58476D1CE4E5B9;
    t = (t ^ (t >> 27)) * 64'h94D049BB133111EB;
    z = t ^ (t >> 31);
endtask

task automatic sm_blk(output logic [127:0] b);
    logic [63:0] hi, lo;
    sm_next(hi);
    sm_next(lo);
    b = {hi, lo};
endtask

// ---------------- acesso a memoria pela interface MEMORY DATA ----------------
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

// resumo de n blocos da memoria: primeiro, ultimo, XOR e soma (mod 2^128)
task automatic digest_mem(input int n, output logic [127:0] first, output logic [127:0] last,
                          output logic [127:0] xr, output logic [127:0] sm);
    logic [127:0] b;
    xr = 128'h0;
    sm = 128'h0;
    for (int i = 0; i < n; i++) begin
        read_block(i, b);
        if (i == 0)     first = b;
        if (i == n - 1) last  = b;
        xr = xr ^ b;
        sm = sm + b;
    end
endtask

// ---------------- controle do engine ----------------
task automatic pulse_start();
    @(posedge clk); #1;
    start = 1'b1;
    @(posedge clk); #1;
    start = 1'b0;
endtask

// espera busy cair; devolve ciclos esperados (limite evita travar o testbench)
task automatic wait_idle(input int max_cycles, output int cycles);
    cycles = 0;
    @(posedge clk); #1;
    while (busy !== 1'b0 && cycles < max_cycles) begin
        @(posedge clk); #1;
        cycles++;
    end
    if (busy !== 1'b0) begin
        errors++;
        checks++;
        $display("FAIL [engine]: busy nao caiu em %0d ciclos", max_cycles);
    end
endtask

task automatic configure(input logic [2:0] m, input logic d, input logic [127:0] k,
                         input logic [127:0] i, input logic [127:0] c, input int n);
    mode       = m;
    decrypt    = d;
    key        = k;
    iv         = i;
    counter    = c;
    num_blocks = 9'(n);
endtask

// executa uma operacao completa sobre a memoria que o engine usa in-place
task automatic run_engine(output int cycles);
    mem_sel_aes = 1'b1;
    pulse_start();
    wait_idle(200000, cycles);
    mem_sel_aes = 1'b0;
endtask

task automatic env_reset();
    rst_n = 1'b0;
    start = 1'b0;
    mem_sel_aes = 1'b0;
    ext_en = 1'b0; ext_we = 1'b0;
    repeat (3) @(posedge clk);
    #1;
    rst_n = 1'b1;
    @(posedge clk); #1;
endtask
