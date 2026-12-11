#!/usr/bin/env python3
"""Kernel: eigenen Pubkey einsetzen, CMS-Gate NOPen.
Nutzung: patch_kernel.py kern.bin own_pub.der out.bin"""
import sys
KEY=0x74dc00; SEED=0x74dd20; GATE=0x7399a2
k=bytearray(open(sys.argv[1],'rb').read())
own=open(sys.argv[2],'rb').read()
assert len(own)==270, 'DER muss 270 Byte sein'
seed=bytes(k[SEED:SEED+32]); assert len(seed)==32
for i in range(288):
    k[KEY+i]=(own[i] if i<270 else 0) ^ seed[i%32]
assert k[GATE:GATE+6]==bytes.fromhex('0f8557040000'), k[GATE:GATE+6].hex()
k[GATE:GATE+6]=b'\x90'*6
dec=bytes(k[KEY+i]^seed[i%32] for i in range(288))
assert dec[:270]==own, 'Roundtrip fehlgeschlagen'
assert dec[270:]==bytes(18), 'Padding nicht null'
open(sys.argv[3],'wb').write(k)
print('ok: Key gesetzt, Gate genullt, Roundtrip bestaetigt')
