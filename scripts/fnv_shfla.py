#!/usr/bin/env python3
"""Prüfwert in init.shfla neu rechnen. Nutzung: fnv_shfla.py init shfla [out]"""
import sys, struct
M=(1<<64)-1; B=0x14650fb0739d0383; P=0x100000001b3
def fnv(b,h=B):
    for x in b: h=((h^x)*P)&M
    return h
init=open(sys.argv[1],'rb').read()
sh=bytearray(open(sys.argv[2],'rb').read())
off,ln=struct.unpack_from('<QQ',sh,0x10)
h=fnv(init[off:off+ln])
sh[0x20:0x28]=h.to_bytes(8,'little')
out=sys.argv[3] if len(sys.argv)>3 else sys.argv[2]
open(out,'wb').write(sh)
print('hash %016x  bereich %#x+%#x'%(h,off,ln))
