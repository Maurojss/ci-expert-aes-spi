#!/usr/bin/env python3
"""Modelo de referência em software para os modos ECB, CBC e CTR do AES-128 (Semana 6).

Uso:
    python3 scripts/gen_aes_modes_vectors.py

Saídas (sobrescreve):
    tb/minisoc_aes/minisoc_aes_nist_vectors.svh    (vetores publicados do NIST SP 800-38A)
    tb/minisoc_aes/minisoc_aes_modes_vectors.svh   (resumos dos casos pseudoaleatórios)

O que o script faz:
  1. Implementa o AES-128 (cifra e decifra, FIPS-197) e os modos ECB, CBC e CTR em Python puro,
     sem bibliotecas externas.
  2. Valida o modelo antes de gerar qualquer arquivo: Apêndices B e C.1 do FIPS-197 e os vetores
     de ECB, CBC e CTR do NIST SP 800-38A (AES-128, quatro blocos cada). Se uma conferência falhar,
     o script aborta.
  3. Gera dados pseudoaleatórios determinísticos (SplitMix64, o mesmo gerador que o testbench
     implementa em SystemVerilog) e grava, para cada caso (modo, direção, número de blocos),
     um resumo da saída esperada: primeiro bloco, último bloco, XOR de todos os blocos e soma
     (mod 2^128) de todos os blocos.

Convenções (premissas do projeto, ver docs/architecture/aes_engine_memoria_v1.0.md):
  - Bloco de 128 bits, byte 0 no MSB. Na memória, a palavra 0 do bloco e [127:96].
  - CBC: C0 = IV. Na decifra, P_i = D(C_i) XOR C_(i-1).
  - CTR: o COUNTER escrito e o contador do bloco 0; o incremento e de 1 por bloco,
    sobre 128 bits, módulo 2^128. A direção (DECRYPT) não muda o resultado.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "tb" / "minisoc_aes" / "minisoc_aes_modes_vectors.svh"
OUT_NIST = ROOT / "tb" / "minisoc_aes" / "minisoc_aes_nist_vectors.svh"
M128 = (1 << 128) - 1
M64 = (1 << 64) - 1

# ----------------------------------------------------------------------------- AES-128
def xtime(a):
    return ((a << 1) & 0xFF) ^ (0x1B if a & 0x80 else 0)


def gmul(a, b):
    p = 0
    while b:
        if b & 1:
            p ^= a
        a = xtime(a)
        b >>= 1
    return p


def _inv(a):
    r = 1
    for _ in range(254):
        r = gmul(r, a)
    return r


def _rotl8(b, n):
    return ((b << n) | (b >> (8 - n))) & 0xFF


SBOX = [(_inv(x) ^ _rotl8(_inv(x), 1) ^ _rotl8(_inv(x), 2) ^ _rotl8(_inv(x), 3) ^ _rotl8(_inv(x), 4) ^ 0x63) for x in range(256)]
INV_SBOX = [0] * 256
for _i, _v in enumerate(SBOX):
    INV_SBOX[_v] = _i


def to_bytes(x):
    return list(x.to_bytes(16, "big"))


def from_bytes(b):
    return int.from_bytes(bytes(b), "big")


def expand_key(key):
    w = [to_bytes(key)[4 * i:4 * i + 4] for i in range(4)]
    rcon = 1
    for i in range(4, 44):
        t = list(w[i - 1])
        if i % 4 == 0:
            t = t[1:] + t[:1]
            t = [SBOX[b] for b in t]
            t[0] ^= rcon
            rcon = xtime(rcon)
        w.append([a ^ b for a, b in zip(w[i - 4], t)])
    return [from_bytes(sum(w[4 * r:4 * r + 4], [])) for r in range(11)]


def sub_bytes(s, box):
    return [box[b] for b in s]


def shift_rows(s):
    return [s[(r + 4 * ((c + r) % 4))] for c in range(4) for r in range(4)]


def inv_shift_rows(s):
    return [s[(r + 4 * ((c - r) % 4))] for c in range(4) for r in range(4)]


def mix_columns(s, inv=False):
    out = []
    m = [[14, 11, 13, 9], [9, 14, 11, 13], [13, 9, 14, 11], [11, 13, 9, 14]] if inv else \
        [[2, 3, 1, 1], [1, 2, 3, 1], [1, 1, 2, 3], [3, 1, 1, 2]]
    for c in range(4):
        a = s[4 * c:4 * c + 4]
        for r in range(4):
            v = 0
            for k in range(4):
                v ^= gmul(a[k], m[r][k])
            out.append(v)
    return out


def xor_blk(a, b):
    return [x ^ y for x, y in zip(a, b)]


def encrypt_block(rks, blk):
    s = xor_blk(to_bytes(blk), to_bytes(rks[0]))
    for r in range(1, 10):
        s = xor_blk(mix_columns(shift_rows(sub_bytes(s, SBOX))), to_bytes(rks[r]))
    s = xor_blk(shift_rows(sub_bytes(s, SBOX)), to_bytes(rks[10]))
    return from_bytes(s)


def decrypt_block(rks, blk):
    s = xor_blk(to_bytes(blk), to_bytes(rks[10]))
    for r in range(9, 0, -1):
        s = sub_bytes(inv_shift_rows(s), INV_SBOX)
        s = mix_columns(xor_blk(s, to_bytes(rks[r])), inv=True)
    s = xor_blk(sub_bytes(inv_shift_rows(s), INV_SBOX), to_bytes(rks[0]))
    return from_bytes(s)


# ----------------------------------------------------------------------------- modos
MODE_ECB, MODE_CBC, MODE_CTR = 0, 1, 5      # codificacao de AES_CONTROL[4:2] (premissa P9)
MODE_NAME = {MODE_ECB: "ECB", MODE_CBC: "CBC", MODE_CTR: "CTR"}


def run_mode(mode, decrypt, key, iv, counter, blocks):
    rks = expand_key(key)
    out = []
    if mode == MODE_ECB:
        for b in blocks:
            out.append(decrypt_block(rks, b) if decrypt else encrypt_block(rks, b))
    elif mode == MODE_CBC:
        prev = iv
        for b in blocks:
            if not decrypt:
                c = encrypt_block(rks, b ^ prev)
                out.append(c)
                prev = c
            else:
                out.append(decrypt_block(rks, b) ^ prev)
                prev = b
    elif mode == MODE_CTR:
        ctr = counter
        for b in blocks:
            out.append(b ^ encrypt_block(rks, ctr))
            ctr = (ctr + 1) & M128
    else:
        raise ValueError("modo nao suportado")
    return out


# ----------------------------------------------------------------------------- gerador
class SplitMix64:
    """Mesmo gerador do testbench (tarefa splitmix_next em SystemVerilog)."""
    def __init__(self, seed):
        self.s = seed & M64

    def next(self):
        self.s = (self.s + 0x9E3779B97F4A7C15) & M64
        z = self.s
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & M64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & M64
        return z ^ (z >> 31)

    def blk(self):
        hi = self.next()
        lo = self.next()
        return (hi << 64) | lo


# ----------------------------------------------------------------------------- vetores publicados
NIST_KEY = 0x2B7E151628AED2A6ABF7158809CF4F3C
NIST_PT = [0x6BC1BEE22E409F96E93D7E117393172A, 0xAE2D8A571E03AC9C9EB76FAC45AF8E51,
           0x30C81C46A35CE411E5FBC1191A0A52EF, 0xF69F2445DF4F9B17AD2B417BE66C3710]
NIST_ECB = [0x3AD77BB40D7A3660A89ECAF32466EF97, 0xF5D3D58503B9699DE785895A96FDBAAF,
            0x43B1CD7F598ECE23881B00E3ED030688, 0x7B0C785E27E8AD3F8223207104725DD4]
NIST_IV = 0x000102030405060708090A0B0C0D0E0F
NIST_CBC = [0x7649ABAC8119B246CEE98E9B12E9197D, 0x5086CB9B507219EE95DB113A917678B2,
            0x73BED6B8E3C1743B7116E69E22229516, 0x3FF1CAA1681FAC09120ECA307586E1A7]
NIST_CTR0 = 0xF0F1F2F3F4F5F6F7F8F9FAFBFCFDFEFF
NIST_CTR = [0x874D6191B620E3261BEF6864990DB6CE, 0x9806F66B7970FDFF8617187BB9FFFDFF,
            0x5AE4DF3EDBD5D35E5B4F09020DB03EAB, 0x1E031DDA2FBE03D1792170A0F3009CEE]


def self_check():
    # FIPS-197 Apendice B e C.1
    rk = expand_key(0x2B7E151628AED2A6ABF7158809CF4F3C)
    assert rk[10] == 0xD014F9A8C9EE2589E13F0CC8B6630CA6, "Apendice A.1: ultima round key"
    assert encrypt_block(rk, 0x3243F6A8885A308D313198A2E0370734) == 0x3925841D02DC09FBDC118597196A0B32, "Apendice B"
    rk = expand_key(0x000102030405060708090A0B0C0D0E0F)
    ct = encrypt_block(rk, 0x00112233445566778899AABBCCDDEEFF)
    assert ct == 0x69C4E0D86A7B0430D8CDB78070B4C55A, "Apendice C.1 cifra"
    assert decrypt_block(rk, ct) == 0x00112233445566778899AABBCCDDEEFF, "Apendice C.1 decifra"
    # NIST SP 800-38A
    assert run_mode(MODE_ECB, 0, NIST_KEY, 0, 0, NIST_PT) == NIST_ECB, "ECB cifra"
    assert run_mode(MODE_ECB, 1, NIST_KEY, 0, 0, NIST_ECB) == NIST_PT, "ECB decifra"
    assert run_mode(MODE_CBC, 0, NIST_KEY, NIST_IV, 0, NIST_PT) == NIST_CBC, "CBC cifra"
    assert run_mode(MODE_CBC, 1, NIST_KEY, NIST_IV, 0, NIST_CBC) == NIST_PT, "CBC decifra"
    assert run_mode(MODE_CTR, 0, NIST_KEY, 0, NIST_CTR0, NIST_PT) == NIST_CTR, "CTR cifra"
    assert run_mode(MODE_CTR, 1, NIST_KEY, 0, NIST_CTR0, NIST_CTR) == NIST_PT, "CTR decifra"
    # CTR com carry no contador de 128 bits
    out = run_mode(MODE_CTR, 0, NIST_KEY, 0, (1 << 64) - 1, [0, 0])
    r = expand_key(NIST_KEY)
    assert out == [encrypt_block(r, (1 << 64) - 1), encrypt_block(r, 1 << 64)], "CTR carry"


def h(v, bits=128):
    return f"{bits}'h{v:0{bits // 4}x}"


def digest(out):
    x = 0
    s = 0
    for b in out:
        x ^= b
        s = (s + b) & M128
    return out[0], out[-1], x, s


# Casos pseudoaleatorios: (id, modo, decrypt, n_blocos, observacao, override_counter)
def build_cases():
    cases = []
    cid = 1
    for mode in (MODE_ECB, MODE_CBC, MODE_CTR):
        for dec in (0, 1):
            for n in (1, 2, 256):
                cases.append((cid, mode, dec, n, f"{MODE_NAME[mode]} {'dec' if dec else 'enc'} n={n}", None))
                cid += 1
    # CTR com carry no contador de 128 bits (3 blocos cada)
    carry = [
        ("CTR enc carry word3->word2", 0x000000000000000000000000FFFFFFFE),
        ("CTR enc carry word2->word1", 0x0000000000000000FFFFFFFFFFFFFFFE),
        ("CTR enc wrap 2^128", 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFE),
    ]
    for name, ctr0 in carry:
        cases.append((cid, MODE_CTR, 0, 3, name, ctr0))
        cid += 1
    return cases


def main():
    self_check()
    cases = build_cases()
    nist = []
    nist.append("// minisoc_aes_nist_vectors.svh  --  GERADO por scripts/gen_aes_modes_vectors.py. Nao edite a mao.")
    nist.append("// Vetores publicados do NIST SP 800-38A (AES-128, ECB, CBC e CTR, 4 blocos cada).")
    nist.append(f"nist_key = {h(NIST_KEY)};")
    nist.append(f"nist_iv  = {h(NIST_IV)};")
    nist.append(f"nist_ctr0 = {h(NIST_CTR0)};")
    for nm, arr in (("pt", NIST_PT), ("ecb", NIST_ECB), ("cbc", NIST_CBC), ("ctr", NIST_CTR)):
        for i in range(4):
            nist.append(f"nist_{nm}[{i}] = {h(arr[i])};")
    OUT_NIST.write_text("\n".join(nist) + "\n")

    lines = []
    w = lines.append
    w("// minisoc_aes_modes_vectors.svh  --  GERADO por scripts/gen_aes_modes_vectors.py. Nao edite a mao.")
    w("// Resumos (primeiro bloco, ultimo bloco, XOR e soma de todos os blocos) da saida esperada dos")
    w("// casos pseudoaleatorios. Os dados de entrada sao gerados no testbench com SplitMix64")
    w("// (semente = id do caso; chave, IV e contador sao as tres primeiras saidas, depois os blocos).")
    w("")
    w(f"// {len(cases)} casos pseudoaleatorios")
    for k, (cid, mode, dec, n, name, ovr) in enumerate(cases):
        g = SplitMix64(cid)
        key, iv, ctr = g.blk(), g.blk(), g.blk()
        if ovr is not None:
            ctr = ovr
        blocks = [g.blk() for _ in range(n)]
        out = run_mode(mode, dec, key, iv, ctr, blocks)
        first, last, xr, sm = digest(out)
        w(f"// caso {cid}: {name}")
        w(f"case_id[{k}] = {cid}; case_mode[{k}] = 3'd{mode}; case_dec[{k}] = 1'b{dec}; case_n[{k}] = {n};")
        w(f"case_ovr_valid[{k}] = 1'b{0 if ovr is None else 1}; case_ovr_ctr[{k}] = {h(ovr if ovr is not None else 0)};")
        w(f"case_first[{k}] = {h(first)}; case_last[{k}] = {h(last)};")
        w(f"case_xor[{k}] = {h(xr)}; case_sum[{k}] = {h(sm)};")
    OUT.write_text("\n".join(lines) + "\n")
    print(f"ok: {len(cases)} casos, {OUT.relative_to(ROOT)} e {OUT_NIST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
