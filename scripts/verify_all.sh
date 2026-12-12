#!/bin/sh
# Gegenproben inkl. IMA-Kette.
# Nutzung: verify_all.sh out.out cpio flatkc forticrack pubkey ext3 dec.bin flatkc.orig
# KEEP=1 laesst das entschluesselte Image liegen.
set -e
OUT=$1; CPIO=$2; FK=$3; FC=$4; PUB=$5; EXT3=$6; DEC=$7; OFK=$8
SD=$(cd "$(dirname "$0")" && pwd)
OD="out_$(basename "$OUT" | cut -d. -f1)"
clean(){ rm -f h1 h2 v.dec v.mbr v.mbr.o v.ext3 v.tr v.tr.o fk.msg v.db v.fc v.init v.bininit v.shfla v.sig v.flatkc.chk v.rootfs.gz.chk v.hash_bin.sha256; [ "${KEEP:-0}" = 1 ] || rm -rf "$OD"; }
trap clean EXIT
rm -rf "$OD"
python3 "$FC" "$OUT" FGT >/dev/null

gunzip -c "$OD/rootfs.decrypted.gz" | sha256sum | cut -d' ' -f1 > h1
sha256sum "$CPIO" | cut -d' ' -f1 > h2
if cmp -s h1 h2; then echo "ok: cpio-hash"; else echo "FEHLER: cpio-hash"; exit 1; fi

if [ "$(sha256sum "$OD/flatkc" | cut -d' ' -f1)" = "$(sha256sum "$FK" | cut -d' ' -f1)" ]; then
  echo "ok: kernel"; else echo "FEHLER: kernel"; exit 1; fi

python3 - "$OD/flatkc" "$OFK" <<'PY'
import sys
new = open(sys.argv[1], "rb").read(); old = open(sys.argv[2], "rb").read()
assert new[0:4] == old[0:4], "Kopfmagic"
ln = int.from_bytes(new[0x58:0x5c], "little"); lo = int.from_bytes(old[0x58:0x5c], "little")
assert new[4:8] == (0x5c + ln).to_bytes(4, "little"), "Laengenfeld 0x04"
assert old[4:8] == (0x5c + lo).to_bytes(4, "little"), "Laengenfeld Original"
assert new[0x5c:0x5c+ln] == old[0x5c:0x5c+lo].replace(b"65536", b"262144"), "Cmdline"
assert not any(new[0x5c+ln:0x200]) and not any(old[0x5c+lo:0x200]), "Cmdline-Padding"
assert new[0x200:0x203] == b"\x1f\x8b\x08", "gzip-Kopf"
assert new[0x204:0x20a] == old[0x204:0x20a], "gzip mtime/xfl/os"
fn = lambda b: b[0x20a:b.index(b"\x00", 0x20a)]
assert fn(new) == fn(old), "gzip FNAME"
PY
echo "ok: flatkc-kopf"

if [ "$(python3 -c "import sys;print(open(sys.argv[1],'rb').read(2).hex())" "$OD/rootfs.decrypted.gz")" = "1f8b" ]; then
  echo "ok: gzip-kopf"; else echo "FEHLER: gzip-kopf"; exit 1; fi

python3 "$SD/decrypt_body.py" "$OUT" "$SD/../keys/rc4.key" v.dec
[ "$(stat -c%s v.dec)" = 268435968 ] || { echo "FEHLER: Klartextlaenge"; exit 1; }
python3 - "$OUT" <<'PY'
import sys
b = open(sys.argv[1], "rb").read()
assert int.from_bytes(b[-2338:-2334], "little") == 268435968, "Laengenfeld"
PY
echo "ok: laengenfeld"

dd if=v.dec bs=512 count=1 2>/dev/null > v.mbr
head -c 512 "$DEC" > v.mbr.o
cmp -s v.mbr v.mbr.o && echo "ok: mbr" || { echo "FEHLER: mbr"; exit 1; }

dd if=v.dec bs=512 skip=1 count=524288 2>/dev/null > v.ext3
cmp -s v.ext3 "$EXT3" && echo "ok: ext3" || { echo "FEHLER: ext3"; exit 1; }

tail -c 2334 "$OUT" > v.tr
tail -c 2334 "$DEC" > v.tr.o
cmp -s v.tr v.tr.o && echo "ok: trailer" || { echo "FEHLER: trailer"; exit 1; }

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
             ("/hash_bin.sha256", "v.hash_bin.sha256")):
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
