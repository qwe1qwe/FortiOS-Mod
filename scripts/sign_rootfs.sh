#!/bin/sh
# body.gz -> rootfs.gz (RC4 + Raw-Signatur)
# Nutzung: sign_rootfs.sh body.gz own.key rc4hex out.gz
set -e
B=$1; K=$2; RC4=$3; OUT=$4
SD=$(cd "$(dirname "$0")" && pwd)
"$SD"/rc4f "$RC4" "$B" enc.bin
python3 - "$RC4" <<'PY'
import sys, hashlib
k=bytes.fromhex(sys.argv[1]); e=open('enc.bin','rb').read()
m=bytearray(256); m[0]=0; m[1]=1; m[2:0x9f]=b'\xff'*157; m[0x9f]=0
m[0xa0:0xc0]=hashlib.sha256(e).digest(); m[0xc0:0xe0]=bytes(32); m[0xe0:0x100]=k
open('msg.bin','wb').write(bytes(m))
PY
openssl rsautl -sign -raw -inkey "$K" -in msg.bin -out sig.bin
cat enc.bin sig.bin > "$OUT"
echo "signiert: $OUT"
