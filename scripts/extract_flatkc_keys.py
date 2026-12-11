#!/usr/bin/env python3
"""Zieht ForensiK-Pubkey (DER) + rootfs-RC4-Key aus flatkc. Ablauf wie forticrack.
Nutzung: extract_flatkc_keys.py <flatkc>   (schreibt nach keys/)"""
import sys, os, subprocess, importlib.util
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.join(HERE,"..")
spec=importlib.util.spec_from_file_location("fc",os.path.join(ROOT,"..","forticrack_8.0.3.py"))
fc=importlib.util.module_from_spec(spec); spec.loader.exec_module(fc)
kc=open(sys.argv[1] if len(sys.argv)>1 else os.path.join(ROOT,"..","forti","backup","flatkc"),"rb").read()
kern=fc.kernel_raw(kc)
o,w,xk,n,e,der=fc.find_rsa(kern)
open(os.path.join(HERE,"..","keys","rsa_pub.der"),"wb").write(der)
open(os.path.join(HERE,"..","keys","rc4_rootfs.key"),"wb").write(xk)
print("DER @0x%x xorkey @0x%x e=%d bits=%d" % (o,w,e,n.bit_length()))
print("rc4_rootfs.key geschrieben:", xk.hex())
