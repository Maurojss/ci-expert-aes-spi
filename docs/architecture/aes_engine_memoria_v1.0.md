# Engine AES e memória compartilhada — v1.0 (Semana 6)

Documento de projeto de `minisoc_aes_top` e `minisoc_memory`. Complementa
[`microarquitetura_v1.0.md`](microarquitetura_v1.0.md) (seções 3 e 4) e
[`spi_regbank_pll_v1.0.md`](spi_regbank_pll_v1.0.md) (mapa de registradores).

> **Estado: rascunho a conferir com o Block Guide.** As seções 7 e 8 do Block Guide não estão em
> `docs/spec/`. O backlog fixa: memória de 1024 × 32 bits, porta única síncrona, sem reset, ownership
> por `MEM_SEL_AES`; captura de KEY, IV, COUNTER, MODE, DECRYPT e NUM_BLOCKS no START; quatro palavras
> por bloco com escrita in-place; BUSY, DONE, ERROR e BLOCKS_DONE; modos ECB, CBC e CTR; erro para
> NUM_BLOCKS fora de 1..256 ou MODE reservado. O resto é **premissa** (seção 7 deste documento).

---

## 1. Hierarquia

```mermaid
flowchart LR
    RB["minisoc_spi_regbank<br/>(clk)"] -- "key, iv, counter, mode,<br/>decrypt, num_blocks, start" --> TOP
    TOP["minisoc_aes_top<br/>(sys_clk)"] -- "busy, done, error,<br/>blocks_done (+ Gray)" --> RB
    subgraph TOP_B["minisoc_aes_top"]
        FSM["FSM"] --> KE["minisoc_aes_key_exp"]
        FSM --> DP["minisoc_aes_dp"]
        KE -- "round_key" --> DP
    end
    TOP -- "mem_en, we, addr, wdata" --> MEM["minisoc_memory<br/>1024 x 32"]
    MEM -- "rdata" --> TOP
    EXT["interface MEMORY DATA"] <--> MEM
    RB -- "mem_sel_aes" --> MEM
```

O engine reaproveita, sem alteração, `minisoc_aes_key_exp` e `minisoc_aes_dp` da Semana 4. A expansão de
chave é pré-calculada (decisão M3): 11 ciclos depois do START, as 11 round keys estão guardadas, e o
datapath as lê por `round_idx`.

| Módulo | Arquivo | Função |
| --- | --- | --- |
| `minisoc_aes_top` | `rtl/minisoc_aes/minisoc_aes_top.sv` | FSM, captura de configuração, modos, status |
| `minisoc_memory` | `rtl/minisoc_mem/minisoc_memory.sv` | Memória de porta única com ownership |

---

## 2. Interface do engine (domínio `sys_clk`)

| Porta | Dir. | Descrição |
| --- | --- | --- |
| `clk`, `rst_n` | in | `sys_clk` e reset assíncrono (release sincronizado no `minisoc_top`, Semana 7) |
| `start` | in | Pulso de um ciclo. Só é aceito em IDLE |
| `key`, `iv`, `counter` | in | 128 bits cada; **capturados no ciclo do START aceito** |
| `mode[2:0]`, `decrypt`, `num_blocks[8:0]` | in | Idem |
| `busy` | out | 1 do START aceito até o fim (DONE ou ERROR) |
| `done` | out | 1 ao fim de uma execução válida, **até o próximo START aceito** |
| `error` | out | 1 numa configuração inválida, **até o próximo START aceito** |
| `blocks_done[8:0]` | out | Blocos já escritos nesta execução (0 a 256); zerado no START aceito |
| `blocks_done_gray[8:0]` | out | O mesmo contador em código Gray, pronto para a travessia `sys_clk` → `clk` |
| `mem_en`, `mem_we`, `mem_addr[9:0]`, `mem_wdata[31:0]`, `mem_rdata[31:0]` | — | Porta da memória (lado do engine) |

---

## 3. FSM

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> CHECK : start (captura a configuração)
    CHECK --> ERR : configuração inválida
    CHECK --> KEYEXP : válida (dispara a expansão de chave)
    ERR --> IDLE : error = 1
    KEYEXP --> RD : expansão pronta
    RD --> DPSTART : 4 palavras lidas
    DPSTART --> DPWAIT : start do datapath
    DPWAIT --> POST : datapath pronto
    POST --> WR : resultado do bloco
    WR --> RD : próximo bloco
    WR --> DONE : último bloco
    DONE --> IDLE : done = 1
```

| Estado | Ciclos | O que faz |
| --- | --- | --- |
| `IDLE` | — | Espera `start`. Ao aceitar: captura a configuração, zera `done`, `error`, `blocks_done`, `blk_idx`, carrega `prev = IV` |
| `CHECK` | 1 | Valida NUM_BLOCKS e MODE. Se válido, dispara `key_exp` |
| `ERR` | 1 | `error = 1` |
| `KEYEXP` | 11 | Espera `key_exp.done` |
| `RD` | 5 | Pede 4 endereços (um por ciclo) e captura 4 palavras (leitura de 1 ciclo de latência) |
| `DPSTART` | 1 | Dispara o datapath com a entrada do modo |
| `DPWAIT` | 11 | Espera `dp.done` (10 rounds, 1 por ciclo, mais o ciclo em que o `done` registrado é visto) |
| `POST` | 1 | Aplica o pós-processamento do modo; atualiza `prev` ou o contador |
| `WR` | 4 | Escreve 4 palavras |
| `DONE` | 1 | `done = 1`, volta a IDLE |

Custo medido: **22 ciclos por bloco** (RD 5 + DPSTART 1 + DPWAIT 11 + POST 1 + WR 4). Fora o custo por bloco há
CHECK, KEYEXP e DONE: 3 blocos levam 78 ciclos e 256 blocos levam 5644, contados do START até BUSY cair. `busy` cai no mesmo ciclo em que `done` sobe.

---

## 4. Modos

O bloco do engine é sempre cifrado ou decifrado pelo `minisoc_aes_dp`. O que muda é a entrada do
datapath (`din`) e o pós-processamento (`res`):

| Modo | Código | `din` | `res` (gravado na memória) | Atualização |
| --- | --- | --- | --- | --- |
| ECB, cifra | 0 | `P` | `E(P)` | — |
| ECB, decifra | 0 | `C` | `D(C)` | — |
| CBC, cifra | 1 | `P ^ prev` | `E(P ^ prev)` | `prev = res` |
| CBC, decifra | 1 | `C` | `D(C) ^ prev` | `prev = C` (guardado antes de sobrescrever) |
| CTR (cifra e decifra) | 5 | `counter` | `P ^ E(counter)` | `counter = counter + 1` (128 bits) |

- CBC: `prev` começa em `IV` (C₀). A decifra guarda o **cifrado lido** (`blk_in`), porque a escrita in-place o
  sobrescreve.
- CTR: o `COUNTER` escrito é o contador do bloco 0; o incremento é de 1 por bloco, sobre os 128 bits, módulo 2¹²⁸
  (o carry atravessa as palavras). O bit `DECRYPT` é ignorado: o datapath sempre cifra.
- **Limitação conhecida L1:** PCBC (2), CFB (3) e OFB (4) ficam para a Semana 10. Nesta versão, esses códigos
  geram `ERROR`, como os reservados 6 e 7.

---

## 5. Memória

`minisoc_memory`: 1024 palavras de 32 bits, porta única, escrita e leitura síncronas, **sem reset**.

| Aspecto | Comportamento |
| --- | --- |
| Capacidade | 1024 × 32 bits = 256 blocos de 128 bits; NUM_BLOCKS = 256 ocupa tudo |
| Layout | O bloco `i` ocupa os endereços `4i` a `4i+3`; a palavra `4i` guarda os bits `[127:96]` |
| Leitura | Síncrona: o dado do endereço pedido na borda N aparece em `rdata` depois da borda N |
| Leitura e escrita no mesmo ciclo e endereço | A leitura devolve o valor antigo (read-first) |
| `en = 0` | Nada é escrito e `rdata` mantém o último valor |
| Ownership | `mem_sel_aes = 1`: dono é o engine. `mem_sel_aes = 0`: dono é a interface MEMORY DATA |
| Não-dono | Entradas ignoradas e saída de leitura em 0 |
| Clock | Recebe o clock **já selecionado** (`mem_clk` ou `sys_clk`) |

A troca de dono só é segura com o engine ocioso. O engine **não verifica** `MEM_SEL_AES` no START: o
software precisa colocá-lo em 1 antes. A seleção glitch-free do clock da memória é do `minisoc_top` (Semana 7).

---

## 6. O que fica para a Semana 7

| Item | Onde entra |
| --- | --- |
| Sincronizar `start` e a configuração de `clk` para `sys_clk` (toggle e hold, como no SPI) | `minisoc_top` |
| Sincronizar `busy`, `done`, `error` de `sys_clk` para `clk`; `blocks_done_gray` → binário no destino | `minisoc_top` |
| Multiplexador de clock glitch-free da memória (`mem_clk`/`sys_clk`) e sincronização de `MEM_SEL_AES` | `minisoc_top` |
| Reset com assert assíncrono e release sincronizado por domínio (M6) | `minisoc_top` |

---

## 7. Premissas a conferir com o Block Guide

| # | Premissa adotada | Onde está | Seção do Block Guide |
| --- | --- | --- | --- |
| A1 | Bloco na memória: 4 palavras contíguas, palavra 0 = bits `[127:96]`; blocos a partir do endereço 0, sem registrador de base | `minisoc_aes_top`, TBs | §7 e §8 |
| A2 | Leitura síncrona de 1 ciclo; leitura e escrita simultâneas devolvem o valor antigo | `minisoc_memory` | §7 |
| A3 | O não-dono lê 0 e é ignorado | `minisoc_memory` | §7 |
| A4 | `START` só é aceito em IDLE; com BUSY = 1 é ignorado | `minisoc_aes_top` | §8 |
| A5 | A configuração é capturada no ciclo do START | `minisoc_aes_top` | §8 |
| A6 | `DONE` e `ERROR` ficam em 1 até o próximo START aceito; `BLOCKS_DONE` é zerado no START | `minisoc_aes_top` | §8 |
| A7 | `ERROR` para NUM_BLOCKS = 0 ou > 256, MODE 6 e 7 (reservados) e MODE 2, 3 e 4 (não implementados) | `minisoc_aes_top` | §8 |
| A8 | CTR: contador de 128 bits, +1 por bloco, módulo 2¹²⁸; `COUNTER` é o contador do bloco 0; DECRYPT ignorado | `minisoc_aes_top` | §8.2 |
| A9 | CBC: C₀ = IV; decifra guarda o cifrado antes da escrita in-place | `minisoc_aes_top` | §8.2 |
| A10 | O engine não checa `MEM_SEL_AES` no START | `minisoc_aes_top` | §7 |
| A11 | `BLOCKS_DONE` conta blocos já escritos, 0 a 256 | `minisoc_aes_top` | §6 e §8 |
| A12 | Em erro, nada é lido nem escrito na memória | `minisoc_aes_top` | §8 |

Se o Block Guide divergir, o ponto de ajuste está indicado na coluna "Onde está", e o testbench correspondente
falha apontando o que mudou.

---

## 8. Plano de verificação

| Testbench | Foco |
| --- | --- |
| `tb_minisoc_memory` | 1024 endereços sem aliasing, bordas 0 e 1023, latência de 1 ciclo, read-first, `en = 0`, ownership nos dois sentidos |
| `tb_minisoc_aes_modes` | Vetores do NIST SP 800-38A (ECB, CBC e CTR, 4, 2 e 1 blocos, cifra e decifra); 21 casos pseudoaleatórios com 1, 2 e 256 blocos comparados com o modelo Python (inclui CTR com carry no contador de 128 bits); ida e volta |
| `tb_minisoc_aes_ctrl` | Reset, sequência de status, Gray, DONE sticky, 8 configurações inválidas, limites 1 e 256, START ignorado (inclusive durante CHECK), captura de configuração, CTR com DECRYPT, reset no meio da operação |
| `tb_minisoc_aes_sys` | Banco de registradores + engine + memória programados só pela reg-if, com polling de AES_STATUS |
| `tb_minisoc_w06` | Instancia os quatro em hierarquias separadas |

Modelo de referência: `scripts/gen_aes_modes_vectors.py` (Python puro). Ele se valida contra o FIPS-197
(apêndices B e C.1) e o NIST SP 800-38A antes de gerar os arquivos `.svh`.
