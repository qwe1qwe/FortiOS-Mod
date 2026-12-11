#!/usr/bin/env python3
"""flatkc packen: Header aus Original + gzip. Nutzung: pack_flatkc.py orig_flatkc kern.bin out"""
import sys, gzip, io, zlib
orig=open(sys.argv[1],'rb').read(); k=open(sys.argv[2],'rb').read()
buf=io.BytesIO()
g=gzip.GzipFile(filename='',mode='wb',fileobj=buf,mtime=0,compresslevel=9); g.write(k); g.close()
out=orig[:0x200]+buf.getvalue()
assert zlib.decompressobj(31).decompress(out[0x200:])==k
open(sys.argv[3],'wb').write(out); print('flatkc',len(out))
