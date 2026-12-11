#!/bin/sh
# Gegenproben inkl. IMA-Kette.
# Nutzung: verify_all.sh out.out cpio flatkc forticrack pubkey ext3
# KEEP=1 laesst das entschluesselte Image liegen.
set -e
OUT=$1; CPIO=$2; FK=$3; FC=$4; PUB=$5; EXT3=$6
OD="out_$(basename "$OUT" | cut -d. -f1)"
clean(){ rm -f h1 h2 fk.msg v.db v.fc v.init v.bininit v.shfla v.sig v.flatkc.chk v.rootfs.gz.chk v.hash_bin.sha256; [ "${KEEP:-0}" = 1 ] || rm -rf "$OD"; }
trap clean EXIT
rm -rf "$OD"
python3 "$FC" "$OUT" FGT >/dev/null

gunzip -c "$OD/rootfs.decrypted.gz" | sha256sum | cut -d' ' -f1 > h1
sha256sum "$CPIO" | cut -d' ' -f1 > h2
if cmp -s h1 h2; then echo "ok: cpio-hash"; else echo "FEHLER: cpio-hash"; exit 1; fi

if [ "$(sha256sum "$OD/flatkc" | cut -d' ' -f1)" = "$(sha256sum "$FK" | cut -d' ' -f1)" ]; then
  echo "ok: kernel"; else echo "FEHLER: kernel"; exit 1; fi

if [ "$(python3 -c "import sys;print(open(sys.argv[1],'rb').read(2).hex())" "$OD/rootfs.decrypted.gz")" = "1f8b" ]; then
  echo "ok: gzip-kopf"; else echo "FEHLER: gzip-kopf"; exit 1; fi

for p in flatkc.chk:flatkc.chk rootfs.gz.chk:rootfs.gz.chk .db:db \
         filechecksum:fc hash_bin.sha256:hash_bin.sha256; do
  src=${p%%:*}; dst=v.${p#*:}
  debugfs -R "dump /$src $dst" "$EXT3" 2>/dev/null
  [ -s "$dst" ] || { echo "FEHLER: /$src fehlt im Ext3"; exit 1; }
done

tail -c 256 "$OD/rootfs.gz" > v.sig
if cmp -s v.sig v.rootfs.gz.chk; then echo "ok: rootfs.gz.chk"; else echo "FEHLER: rootfs.gz.chk"; exit 1; fi

openssl pkeyutl -verifyrecover -pubin -keyform DER -inkey "$PUB" -in v.flatkc.chk \
  -pkeyopt rsa_padding_mode:pkcs1 -out fk.msg
if python3 -c "import hashlib,sys;m=open('fk.msg','rb').read();sys.exit(0 if m[-32:]==hashlib.sha256(open('$FK','rb').read()).digest() else 1)"; then
  echo "ok: flatkc.chk"; else echo "FEHLER: flatkc.chk"; exit 1; fi

cpio -i --to-stdout sbin/init < "$CPIO" > v.init
[ -s v.init ] || { echo "FEHLER: sbin/init nicht aus Cpio lesbar"; exit 1; }
cpio -i --to-stdout bin.tar.xz < "$CPIO" | tar -xJ -O ./bin/init > v.bininit
[ -s v.bininit ] || { echo "FEHLER: bin/init nicht aus Tarball lesbar"; exit 1; }
cpio -i --to-stdout bin.tar.xz < "$CPIO" | tar -xJ -O ./bin/init.shfla > v.shfla
[ -s v.shfla ] || { echo "FEHLER: bin/init.shfla nicht aus Tarball lesbar"; exit 1; }

python3 - "$OD" "$FK" <<'PY'
import sys, json, hashlib, zlib
od, fk = sys.argv[1], sys.argv[2]
d = json.load(open("v.db"))
files = d.get("files") if isinstance(d, dict) else None
if files is None and isinstance(d, dict):
    files = next((v for v in d.values() if isinstance(v, list)), None)
assert files, ".db enthaelt keine Dateiliste"
db = {e["path"]: e for e in files}
fc = {}
for l in open("v.fc").read().split():
    t = l.split(",")
    assert len(t) >= 3, "filechecksum-Zeile unlesbar: " + l
    fc[t[0]] = t[2]
hb = {}
for l in open("v.hash_bin.sha256").read().splitlines():
    if "  " in l:
        h, p = l.split("  ", 1)
        hb[p] = h

def datei(f):
    return open(f, "rb").read()

for p, f in (("/rootfs.gz", od + "/rootfs.gz"), ("/flatkc", fk),
             ("/hash_bin.sha256", "v.hash_bin.sha256"), ("/sbin/init", "v.init"),
             ("/bin/init", "v.bininit"), ("/bin/init.shfla", "v.shfla")):
    b = datei(f)
    assert p in db, ".db ohne Eintrag: " + p
    assert db[p]["size"] == len(b), p + ": size"
    assert db[p]["digests"][0]["digest"] == hashlib.sha512(b).hexdigest(), p + ": sha512"

for p, f in (("/rootfs.gz", od + "/rootfs.gz"), ("/flatkc", fk)):
    assert p in fc, "filechecksum ohne Eintrag: " + p
    assert int(fc[p], 16) == (zlib.crc32(datei(f)) & 0xffffffff), p + ": crc"

for p, f in (("/sbin/init", "v.init"), ("/bin/init", "v.bininit"), ("/bin/init.shfla", "v.shfla")):
    assert p in hb, "hash_bin ohne Eintrag: " + p
    assert hb[p] == hashlib.sha256(datei(f)).hexdigest(), p + ": hash_bin"

print("ok: db, filechecksum, hash_bin")
PY
echo "alle Gegenproben bestanden"
