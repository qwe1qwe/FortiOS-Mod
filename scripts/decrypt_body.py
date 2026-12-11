#!/usr/bin/env python3
"""gzip dekomprimieren, dann blockweise XOR-entschlüsseln."""
import sys, zlib
BLOCK = 512
def decrypt_block(ct: bytes, key: bytes) -> bytes:
    out = bytearray(); ko = 0; prev = 0xFF
    for i in range(min(len(ct), BLOCK)):
        cb = ct[i]; x = ((prev ^ cb ^ key[ko]) - ko + 256) & 0xFF
        out.append(x); ko = (ko + 1) & 0x1F; prev = cb
    return bytes(out)
def main():
    raw = open(sys.argv[1], "rb").read(); key = open(sys.argv[2], "rb").read()
    dec = zlib.decompressobj(31); gz = b""
    for i in range(0, len(raw), 65536):
        gz += dec.decompress(raw[i:i+65536])
        if dec.eof: break
    gz += dec.flush()
    out = b"".join(decrypt_block(gz[i:i+BLOCK], key) for i in range(0, len(gz), BLOCK))
    open(sys.argv[3], "wb").write(out)
if __name__ == "__main__": main()
