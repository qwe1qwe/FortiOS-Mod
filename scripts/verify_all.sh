#!/bin/sh
# Gegenproben inkl. IMA-Kette.
# Nutzung: verify_all.sh out.out cpio flatkc forticrack pubkey ext3
set -e
OUT=$1; CPIO=$2; FK=$3; FC=$4; PUB=$5; EXT3=$6
OD="out_$(basename "$OUT" | cut -d. -f1)"
clean(){ rm -f h1 h2 fk.msg v.db v.fc v.init v.bininit v.shfla v.sig v.flatkc.chk v.rootfs.gz.chk v.hash_bin.sha256; }
trap clean EXIT
rm -rf "$OD"
python3 "$FC" "$OUT" FGT >/dev/null

gunzip -c "$OD/rootfs.decrypted.gz" | sha256sum | cut -d' ' -f1 > h1
sha256sum "$CPIO" | cut -d' ' -f1 > h2
if cmp -s h1 h2; then echo "ok: cpio-hash"; else echo "FEHLER: cpio-hash"; exit 1; fi

if [ "$(sha256sum "$OD/flatkc" | cut -d' ' -f1)" = "$(sha256sum "$FK" | cut -d' ' -f1)" ]; then
  echo "ok: kernel"; else echo "FEHLER: kernel"; exit 1; fi

if [ "$(xxd -p -l 2 "$OD/rootfs.decrypted.gz")" = "1f8b" ]; then
  echo "ok: gzip-kopf"; else echo "FEHLER: gzip-kopf"; exit 1; fi

for f in flatkc.chk rootfs.gz.chk .db filechecksum hash_bin.sha256; do
  debugfs -R "dump /$f v.$f" "$EXT3" 2>/dev/null
  [ -s "v.$f" ] || { echo "FEHLER: /$f fehlt im Ext3"; exit 1; }
done
tail -c 256 "$OD/rootfs.gz" > v.sig
if cmp -s v.sig v.rootfs.gz.chk; then echo "ok: rootfs.gz.chk"; else echo "FEHLER: rootfs.gz.chk"; exit 1; fi

openssl pkeyutl -verifyrecover -pubin -keyform DER -inkey "$PUB" -in v.flatkc.chk \
  -pkeyopt rsa_padding_mode:pkcs1 -out fk.msg
if python3 -c "import hashlib,sys;m=open('fk.msg','rb').read();sys.exit(0 if m[-32:]==hashlib.sha256(open('$FK','rb').read()).digest() else 1)"; then
  echo "ok: flatkc.chk"; else echo "FEHLER: flatkc.chk"; exit 1; fi

cpio -i --to-stdout sbin/init < "$CPIO" > v.init
cpio -i --to-stdout bin.tar.xz < "$CPIO" | tar -xJ -O ./bin/init > v.bininit
cpio -i --to-stdout bin.tar.xz < "$CPIO" | tar -xJ -O ./bin/init.shfla > v.shfla

python3 - "$OD" "$FK" <<'PY'
import sys, json, hashlib, zlib
od, fk = sys.argv[1], sys.argv[2]
d = json.load(open("v.db"))
files = d["files"] if isinstance(d, dict) and "files" in d else next(v for v in d.values() if isinstance(v, list))
db = {e["path"]: e for e in files}
fc = dict(l.split(",")[0:3:2] for l in open("v.fc").read().split())
paare = (("/rootfs.gz", od+"/rootfs.gz"), ("/flatkc", fk),
         ("/hash_bin.sha256", "v.hash_bin.sha256"),
         ("/sbin/init", "v.init"), ("/bin/init", "v.bininit"), ("/bin/init.shfla", "v.shfla"))
for p, f in paare:
    b = open(f, "rb").read(); e = db[p]
    assert e["size"] == len(b), p+" size"
    assert e["digests"][0]["digest"] == hashlib.sha512(b).hexdigest(), p+" sha512"
for p, f in (("/rootfs.gz", od+"/rootfs.gz"), ("/flatkc", fk)):
    assert int(fc[p], 16) == (zlib.crc32(open(f, "rb").read()) & 0xffffffff), p+" crc"
hb = {l.split("  ", 1)[1]: l.split("  ", 1)[0] for l in open("v.hash_bin.sha256").read().splitlines() if "  " in l}
for p, f in (("/sbin/init", "v.init"), ("/bin/init", "v.bininit"), ("/bin/init.shfla", "v.shfla")):
    assert hb[p] == hashlib.sha256(open(f, "rb").read()).hexdigest(), p+" hash_bin"
print("ok: db, filechecksum, hash_bin")
PY
