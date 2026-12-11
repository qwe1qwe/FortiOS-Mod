#!/usr/bin/env python3
"""Roh-Image -> .out: gzip(chiffrat)+CRC+Trailer. Byte-bewiesen."""
import sys, zlib
from enc_body import enc_body
P1 = 268435968
ORIG = sys.argv[5] if len(sys.argv) > 5 else "FGT_200F-v8.0.3.F-build0253-FORTINET.out"
HDRLEN = 0x3b
def main():
    src, dst, key, trailer = sys.argv[1], sys.argv[2], sys.argv[3].encode(), sys.argv[4]
    raw = open(ORIG, "rb").read()
    assert raw[:3] == b"\x1f\x8b\x08", ORIG+" ist kein Image"
    hdr = raw[:HDRLEN]
    ct = open(src, "rb").read()[:P1]
    enc = enc_body(ct, key)
    co = zlib.compressobj(9, zlib.DEFLATED, -15)
    body = co.compress(enc) + co.flush()
    crc = zlib.crc32(enc) & 0xFFFFFFFF
    with open(dst, "wb") as f:
        f.write(hdr); f.write(body)
        f.write(crc.to_bytes(4, "little")); f.write((len(enc) & 0xFFFFFFFF).to_bytes(4, "little"))
        f.write(open(trailer, "rb").read())
    print("wrote", dst)
if __name__ == "__main__": main()
