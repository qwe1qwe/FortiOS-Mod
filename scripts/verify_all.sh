#!/bin/sh
# Gegenproben inkl. IMA-Kette.
# Nutzung: verify_all.sh out.out cpio flatkc forticrack pubkey ext3
set -e
OUT=$1; CPIO=$2; FK=$3; FC=$4; PUB=$5; EXT3=$6
OD="out_$(basename "$OUT" | cut -d. -f1)"
rm -rf "$OD"
python3 "$FC" "$OUT" FGT >/dev/null
gunzip -c "$OD/rootfs.decrypted.gz" | sha256sum | cut -d' ' -f1 > h1
sha256sum "$CPIO" | cut -d' ' -f1 > h2
if cmp -s h1 h2; then echo "ok: cpio-hash"; else echo "FEHLER: cpio-hash"; exit 1; fi
if [ "$(sha256sum "$OD/flatkc" | cut -d' ' -f1)" = "$(sha256sum "$FK" | cut -d' ' -f1)" ]; then
  echo "ok: kernel"; else echo "FEHLER: kernel"; exit 1; fi
xxd -l 2 "$OD/rootfs.decrypted.gz" | grep -q '1f8b' && echo "ok: gzip-kopf"
debugfs -R "dump /flatkc.chk fk.chk" "$EXT3" 2>/dev/null
openssl pkeyutl -verifyrecover -pubin -keyform DER -inkey "$PUB" -in fk.chk \
  -pkeyopt rsa_padding_mode:pkcs1 -out fk.msg
python3 -c "import hashlib,sys;m=open('fk.msg','rb').read();sys.exit(0 if m[19:51]==hashlib.sha256(open('$FK','rb').read()).digest() else 1)" \
  && echo "ok: flatkc.chk"
debugfs -R "dump /.db v.db" "$EXT3" 2>/dev/null
debugfs -R "dump /filechecksum v.fc" "$EXT3" 2>/dev/null
python3 - "$OD" "$FK" <<'PY'
import sys, json, hashlib, zlib
od, fk = sys.argv[1], sys.argv[2]
db = {e["path"]: e for e in json.load(open("v.db"))["files"]}
fc = dict(l.split(",")[0:3:2] for l in open("v.fc").read().split())
for p, f in (("/rootfs.gz", od+"/rootfs.gz"), ("/flatkc", fk)):
    d = open(f, "rb").read(); e = db[p]
    assert e["size"] == len(d), p+" size"
    assert e["digests"][0]["digest"] == hashlib.sha512(d).hexdigest(), p+" sha512"
    assert int(fc[p], 16) == (zlib.crc32(d) & 0xffffffff), p+" crc"
print("ok: db + filechecksum")
PY
rm -f h1 h2 fk.chk fk.msg v.db v.fc
