#!/usr/bin/env python3
"""Build-Label-Patch in /bin/init und .shfla-Pruefwert nachziehen.
Nutzung: patch_init.py init.bin init.shfla out_init out_shfla"""
import sys, struct
OFF=0x2d639d; OLD=bytes.fromhex('89c7'); OLD2=bytes.fromhex('31ff')
NEW=bytes.fromhex('bf01000000ff1568db4a04')
M=(1<<64)-1; B=0x14650fb0739d0383; P=0x100000001b3
def fnv(b,h=B):
    for x in b: h=((h^x)*P)&M
    return h
d=bytearray(open(sys.argv[1],'rb').read())
if d[OFF:OFF+len(NEW)]!=NEW:
    assert d[OFF:OFF+2] in (OLD,OLD2), d[OFF:OFF+2].hex()
    d[OFF:OFF+len(NEW)]=NEW
J=0x2d9779
if d[J:J+6]!=b'\x90'*6:
    assert d[J:J+2]==bytes.fromhex('0f88'), d[J:J+2].hex()
    d[J:J+6]=b'\x90'*6
sh=bytearray(open(sys.argv[2],'rb').read())
o,l=struct.unpack_from('<QQ',sh,0x10)
sh[0x20:0x28]=fnv(bytes(d[o:o+l])).to_bytes(8,'little')
open(sys.argv[3],'wb').write(d); open(sys.argv[4],'wb').write(sh)
print('exit(1) erzwungen, js genullt, hash neu')
