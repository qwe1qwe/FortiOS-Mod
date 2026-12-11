#!/usr/bin/env python3
"""Build-Label-Patch in /bin/init und .shfla-Pruefwert nachziehen.
Nutzung: patch_init.py init.bin init.shfla out_init out_shfla"""
import sys, struct
OFF=0x2d639d; OLD=bytes.fromhex('89c7'); NEW=bytes.fromhex('31ff')
M=(1<<64)-1; B=0x14650fb0739d0383; P=0x100000001b3
def fnv(b,h=B):
    for x in b: h=((h^x)*P)&M
    return h
d=bytearray(open(sys.argv[1],'rb').read())
assert d[OFF:OFF+2] in (OLD,NEW), d[OFF:OFF+2].hex()
d[OFF:OFF+2]=NEW
sh=bytearray(open(sys.argv[2],'rb').read())
o,l=struct.unpack_from('<QQ',sh,0x10)
sh[0x20:0x28]=fnv(bytes(d[o:o+l])).to_bytes(8,'little')
open(sys.argv[3],'wb').write(d); open(sys.argv[4],'wb').write(sh)
print('patch %s -> %s, hash neu'%(OLD.hex(),NEW.hex()))
