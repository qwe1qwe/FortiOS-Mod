#!/usr/bin/env python3
"""decrypt(mod.out[:P1]) == Klartextfenster? Erwartung: no diff."""
import sys, zlib
from decrypt_body import decrypt_block
P1 = 268435968; BLOCK = 512
KEY = open(__import__('os').path.join(__import__('os').path.dirname(__file__),'..','keys','rc4.key'),'rb').read()
def main():
    raw = open(sys.argv[1], "rb").read()[:-2334]
    want = open(sys.argv[2], "rb").read()[:P1]
    dec = zlib.decompressobj(31); gz = b""
    for i in range(0, len(raw), 65536):
        gz += dec.decompress(raw[i:i+65536])
        if dec.eof: break
    gz += dec.flush()
    out = b"".join(decrypt_block(gz[i:i+BLOCK], KEY) for i in range(0, len(gz), BLOCK))
    for i in range(min(len(out), P1)):
        if out[i] != want[i]:
            print("diff@", i); return 1
    print("no diff"); return 0
if __name__ == "__main__": sys.exit(main())
