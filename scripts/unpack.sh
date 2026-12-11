#!/usr/bin/env bash
# .out -> dec.bin, p1.ext3, trailer.bin (nur Analyse)
# Nutzung: unpack.sh <firmware.out> <workdir>
set -euo pipefail
OUT="${1:?nutzung: unpack.sh <firmware.out> <workdir>}"
WD="${2:?workdir}"
SD=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$WD"
python3 - "$OUT" "$WD" "$SD" <<'PY'
import sys, zlib, importlib.util, os
out, wd, sd = sys.argv[1], sys.argv[2], sys.argv[3]
spec=importlib.util.spec_from_file_location("fc", os.path.join(sd,"forticrack_8.0.3.py"))
fc=importlib.util.module_from_spec(spec); spec.loader.exec_module(fc)
key=open(os.path.join(sd,"..","keys","rc4.key"),"rb").read()
raw=open(out,"rb").read(); body=raw[:-2334]
d=zlib.decompressobj(31); gz=b""
for i in range(0,len(body),65536):
    gz+=d.decompress(body[i:i+65536])
    if d.eof: break
gz+=d.flush()
B=512
dec=b"".join(fc.decrypt_block(gz[i:i+B],key) for i in range(0,len(gz),B))
open(os.path.join(wd,"dec.bin"),"wb").write(dec)
open(os.path.join(wd,"p1.ext3"),"wb").write(dec[512:512+268435456])
open(os.path.join(wd,"trailer.bin"),"wb").write(raw[-2334:])
print("dec",len(dec),"-> p1.ext3, trailer.bin")
PY
echo "fertig in $WD"
