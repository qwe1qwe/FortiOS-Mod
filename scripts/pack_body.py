#!/usr/bin/env python3
"""Cpio -> gzip mit festem Kopf. Nutzung: pack_body.py cpio out.gz"""
import sys, gzip, io, zlib
cp=open(sys.argv[1],'rb').read()
buf=io.BytesIO()
g=gzip.GzipFile(filename='',mode='wb',fileobj=buf,mtime=0,compresslevel=9); g.write(cp); g.close()
gz=bytearray(buf.getvalue()); gz[9]=3; gz=bytes(gz)
assert gz[:10]==bytes.fromhex('1f8b0800000000000203')
assert zlib.decompressobj(31).decompress(gz)==cp
open(sys.argv[2],'wb').write(gz); print('gz',len(gz))
