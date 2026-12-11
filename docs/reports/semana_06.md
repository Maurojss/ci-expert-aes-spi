# Semana 6 — Engine AES e memória compartilhada

## O que foi feito

- `minisoc_memory` (`rtl/minisoc_mem/minisoc_memory.sv`): 1024 × 32 bits, porta única, leitura e escrita síncronas,
  sem reset, com ownership por `MEM_SEL_AES` (o não-dono é ignorado e lê 0).
- `minisoc_aes_top` (`rtl/minisoc_aes/minisoc_aes_top.sv`): FSM de dez estados que captura KEY, IV, COUNTER, MODE,
  DECRYPT e NUM_BLOCKS no START, valida a configuração, expande a chave, lê quatro palavras por bloco, usa o
  `minisoc_aes_dp` da Semana 4 e escreve o resultado in-place. Entrega BUSY, DONE, ERROR, BLOCKS_DONE e o mesmo
  contador em código Gray.
- **Modos ECB, CBC e CTR**, em cifra e decifra. PCBC, CFB e OFB ficam para a Semana 10 e geram `ERROR`
  (limitação conhecida L1, registrada no documento de projeto).
- **Detecção de configuração inválida**: NUM_BLOCKS 0 ou maior que 256, MODE reservado (6 e 7) e MODE ainda não
  implementado (2, 3 e 4). Em erro, nada é lido nem escrito na memória.
- **Modelo de referência em Python** (`scripts/gen_aes_modes_vectors.py`): AES-128 e os três modos em Python puro. Ele
  se valida contra o FIPS-197 e o NIST SP 800-38A antes de gerar `minisoc_aes_nist_vectors.svh` e
  `minisoc_aes_modes_vectors.svh`.
- **Testbenches modulares**, no padrão das semanas anteriores (`STANDALONE`, `run_tests`, topo hierárquico):
  - `tb/minisoc_mem/tb_minisoc_memory.sv`
  - `tb/minisoc_aes/tb_minisoc_aes_modes.sv` (modos)
  - `tb/minisoc_aes/tb_minisoc_aes_ctrl.sv` (FSM, status, erros)
  - `tb/minisoc_aes/tb_minisoc_aes_sys.sv` (banco de registradores + engine + memória pela reg-if)
  - `tb/tb_minisoc_w06.sv`: topo integrador com `u_tb_mem`, `u_tb_modes`, `u_tb_ctrl` e `u_tb_sys`.
  - `tb/minisoc_aes/minisoc_aes_env.svh`: ambiente compartilhado (memória, engine, gerador SplitMix64, tarefas de acesso).
- **Makefile**: alvos `sim_mem`, `sim_aes_modes`, `sim_aes_ctrl`, `sim_aes_sys`, `sim_aes_top`, `lint_aes_top`,
  `vectors_w06` e o atalho `w06`; `regress` agora cobre as semanas 1 a 6.
- Documento de projeto: `docs/architecture/aes_engine_memoria_v1.0.md`, com a FSM, o custo por bloco e a tabela de
  premissas a conferir.

## Aviso: dependência do Block Guide

As seções 7 e 8 do Block Guide não estavam disponíveis. O backlog fixou a memória, a captura da configuração,
o formato in-place, os três modos e os dois critérios de erro. **O restante é premissa** (A1 a A12 no documento de
projeto): layout do bloco na memória, semântica de DONE e ERROR, incremento do contador CTR, START durante BUSY e
o comportamento de leitura da memória. O código está organizado para que cada ponto seja uma edição pequena.

## Testes e cobertura

| Testbench | Escopo | Checks |
| --- | --- | --- |
| `tb_minisoc_memory` | 1024 endereços, bordas, latência, read-first, `en = 0`, ownership | 1041 |
| `tb_minisoc_aes_modes` | NIST (ECB, CBC e CTR, 4, 2 e 1 blocos, cifra e decifra), 21 casos pseudoaleatórios com 1, 2 e 256 blocos contra o modelo Python, CTR com carry, ida e volta | 279 |
| `tb_minisoc_aes_ctrl` | Reset, status e Gray, DONE sticky, 8 configurações inválidas, limites 1 e 256, START ignorado, captura de configuração, reset no meio da operação | 88 |
| `tb_minisoc_aes_sys` | Registradores, engine e memória pela reg-if (NIST em 6 modos/direções), erros, reset | 85 |
| `tb_minisoc_w06` | Execução hierárquica integrada dos quatro acima | **1493** |

## Resultados

### Conferência prévia (Verilator 5.020)

| Item | Resultado |
| --- | --- |
| Simulação de `tb_minisoc_w06` | `PASS: 1493 checks da Semana 6 (memoria + engine AES + integracao com registradores) passaram` |
| Lint com `-Wall` de `minisoc_aes_top` e `minisoc_memory` | Sem avisos |
| Defeitos injetados no engine (CBC decifra guardando o valor errado, contador CTR de 64 bits, limite de 257 blocos, chave lida ao vivo em vez de capturada, START durante CHECK) | Os cinco foram detectados |
| Desempenho | 22 ciclos por bloco; 256 blocos em 5644 ciclos |
| `make w06` pelo Makefile reorganizado | `PASS`, e os relatórios `sim_aes_top.rpt` e `lint_aes_top.rpt` são gerados |

### Fluxo oficial (VCS)

Preencher depois de rodar `make w06` no servidor:

| Alvo | Comando | Checks | Erros | Tempo (s) | Status |
| --- | --- | --- | --- | --- | --- |
| `sim_aes_top` | VCS (`tb_minisoc_w06`) | 1493 | | | |
| `lint_aes_top` (`minisoc_memory`) | VCS `+lint=all,noVCDE` | N/A | | | |
| `lint_aes_top` (`minisoc_aes_top`) | VCS `+lint=all,noVCDE` | N/A | | | |

Logs em `reports/sim_aes_top.rpt` e `reports/lint_aes_top.rpt`.

## Decisões e observações

- **Reaproveitamento do datapath.** O engine instancia `minisoc_aes_key_exp` e `minisoc_aes_dp` sem alterá-los. A expansão
  de chave é pré-calculada (decisão M3), então a chave é expandida uma vez por START e usada em todos os blocos.
- **Leitura de memória em cinco ciclos.** A memória tem latência de um ciclo, então o engine pede quatro endereços em
  sequência e captura as quatro palavras no ciclo seguinte ao último pedido. Há espaço para otimizar (por exemplo,
  sobrepor a leitura do próximo bloco ao datapath), mas ficou fora do escopo, pois o foco é a correção.
- **Modelo Python como segunda implementação.** Os 21 casos pseudoaleatórios não carregam os dados esperados: carregam
  resumos (primeiro bloco, último, XOR e soma). O mesmo gerador SplitMix64 existe no Python e no SystemVerilog, e os blocos
  de entrada são recriados no testbench. Isso mantém o repositório pequeno e ainda compara cada bloco de saída
  indiretamente, pois qualquer bloco errado altera o XOR e a soma.
- **Ida e volta como conferência independente.** Cifrar e depois decifrar a mesma memória em cada modo devolve o
  original e não depende do Python.
- **Teste de mutação revelou dois buracos no TB de controle**, corrigidos: a chave lida ao vivo e o START durante CHECK só
  eram detectáveis perturbando a configuração logo no ciclo seguinte ao START.
- **Fora do escopo desta semana.** Travessia `clk` ↔ `sys_clk`, seleção glitch-free do clock da memória, Gray para binário
  no destino e reset sincronizado ficam para o `minisoc_top` (Semana 7). O engine já entrega `blocks_done_gray`.

## Dúvidas para o Block Guide

- Layout do bloco na memória: palavra 0 é `[127:96]`? Os blocos começam no endereço 0, ou há um registrador de base?
- `DONE` e `ERROR` ficam em 1 até o próximo START, ou são pulsos?
- O START com BUSY = 1 é ignorado ou gera `ERROR`?
- Contador CTR: incremento de 128 bits ou só da palavra baixa? O `COUNTER` é o valor do bloco 0 ou do bloco 1?
- O que fazer com os modos 2, 3 e 4 antes da Semana 10: `ERROR` ou execução como outro modo?
- O engine deve verificar `MEM_SEL_AES` no START?
- Leitura e escrita simultâneas na memória: valor antigo (read-first) ou novo?

## Próximos passos

- Rodar `make w06` no servidor, preencher a tabela do VCS e versionar `reports/sim_aes_top.rpt` e `reports/lint_aes_top.rpt`.
- Ler as seções 7 e 8 do Block Guide e fechar a tabela de premissas A1 a A12.
- **Semana 7 (entrega 04/12):** `minisoc_top`, com as travessias de domínio, o mux de clock da memória, o reset sincronizado
  e a integração com SPI e PLL, fechando o RTL v1.0.
