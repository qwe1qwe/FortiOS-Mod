#!/usr/bin/env python3
"""Block-XOR-Verschlüsselung (Inverse von decrypt_block)."""
BLOCK = 512
def enc_body(ct: bytes, key: bytes) -> bytes:
    assert len(key) == 32
    out = bytearray(); nb = (len(ct) + BLOCK - 1) // BLOCK
    for b in range(nb):
        blk = ct[b*BLOCK:(b+1)*BLOCK]; ko = 0; prev = 0xFF
        for p in blk:
            cb = prev ^ key[ko] ^ ((p + ko) & 0xFF)
            out.append(cb); ko = (ko + 1) & 0x1F; prev = cb
    return bytes(out)
