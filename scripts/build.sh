#!/bin/sh
# Vollstaendiger Bau ab entpacktem Image.
# Nutzung: build.sh <workdir> <own.key> <own_pub.der> <original.out>
# Erwartet im workdir: dec.bin p1.ext3 trailer.bin rootfs.cpio
set -e
W=${1:?workdir}; KEY=$2; PUB=$3; ORIG=$4
[ -f "$ORIG" ] || { echo "Original-.out als 4. Argument noetig"; exit 1; }
ORIG=$(cd "$(dirname "$ORIG")" && pwd)/$(basename "$ORIG")
cd "$W"
KEY=$(cd "$(dirname "$KEY")" && pwd)/$(basename "$KEY")
PUB=$(cd "$(dirname "$PUB")" && pwd)/$(basename "$PUB")
S=$(cd "$(dirname "$0")" && pwd)
RC4=$(xxd -p -c 256 "$S/../keys/rc4_rootfs.key")
OUTER=$(tr -d '\n' < "$S/../keys/rc4.key")

[ -x "$S/rc4f" ] || { echo "scripts/rc4f fehlt: gcc -O2 -o scripts/rc4f scripts/rc4f.c"; exit 1; }
[ "$(stat -c%s "$PUB")" = 270 ] || { echo "Pubkey nicht 270 Byte"; exit 1; }
[ "$(openssl rsa -in "$KEY" -modulus -noout | cut -d= -f2)" = \
  "$(openssl rsa -RSAPublicKey_in -inform DER -in "$PUB" -modulus -noout | cut -d= -f2)" ] \
  || { echo "Key und Pubkey passen nicht zusammen"; exit 1; }
for f in dec.bin p1.ext3 trailer.bin rootfs.cpio; do
  [ -f "$f" ] || { echo "fehlt: $f"; exit 1; }
done

echo "[0] Auspacken"
debugfs -R "dump /flatkc flatkc.orig" p1.ext3 2>/dev/null
cpio -i --to-stdout bin.tar.xz < rootfs.cpio > bin.tar.xz
debugfs -R "dump /.db db" p1.ext3 2>/dev/null
debugfs -R "dump /hash_bin.sha256 hash_bin.sha256" p1.ext3 2>/dev/null
for f in flatkc.orig bin.tar.xz db hash_bin.sha256; do [ -s "$f" ] || { echo "dump fehlgeschlagen: $f"; exit 1; }; done
tail -c +513 flatkc.orig | gunzip > kern.bin
mkdir -p bx
tar -xJf bin.tar.xz -C bx ./bin/init ./bin/init.shfla ./bin/db ./bin/db-start \
    ./bin/hostkey_rsa ./bin/hostkey_ed25519
cpio -i --to-stdout sbin/init.real < rootfs.cpio > init.real.bin
musl-gcc -static -O2 -o s-init.new "$S/s-init.c"
if readelf -lW s-init.new | grep -qi interp; then echo "Wrapper nicht statisch"; exit 1; fi

echo "[1] Kernel"
python3 "$S/patch_kernel.py" kern.bin "$PUB" kern2.bin
python3 "$S/patch_cmdline.py" flatkc.orig ramdisk_size=65536 ramdisk_size=262144 kc.base
python3 "$S/pack_flatkc.py" kc.base kern2.bin flatkc.new
openssl dgst -sha256 -sign "$KEY" -out flatkc.chk.new flatkc.new
openssl pkeyutl -verifyrecover -pubin -keyform DER -inkey "$PUB" -in flatkc.chk.new \
  -pkeyopt rsa_padding_mode:pkcs1 -out m.chk
if python3 -c "import hashlib,sys;m=open('m.chk','rb').read();sys.exit(0 if m[-32:]==hashlib.sha256(open('flatkc.new','rb').read()).digest() else 1)"; then
  echo "ok: flatkc.chk"
else echo "FEHLER: flatkc.chk"; exit 1; fi

echo "[2] init"
python3 "$S/patch_init.py" bx/bin/init bx/bin/init.shfla init.new init.shfla.new
python3 "$S/rebuild_tar.py" bin.tar.xz bin.new.tar.xz \
  ./bin/init:init.new ./bin/init.shfla:init.shfla.new
tar -xJf bin.new.tar.xz -O ./bin/init | sha256sum | cut -d' ' -f1 > a
sha256sum init.new | cut -d' ' -f1 > b; cmp a b

echo "[3] rootfs"
python3 "$S/rebuild_cpio.py" rootfs.cpio rootfs.new.cpio \
  bin.tar.xz:bin.new.tar.xz sbin/init:s-init.new
cpio -it < rootfs.new.cpio > /dev/null
python3 "$S/pack_body.py" rootfs.new.cpio body.gz
"$S/sign_rootfs.sh" body.gz "$KEY" "$RC4" rootfs.gz

echo "[4] Pruefdateien"
python3 "$S/update_hashbin.py" hash_bin.sha256 hash_bin.new \
  s-init.new:/sbin/init init.new:/bin/init init.shfla.new:/bin/init.shfla \
  bx/bin/db:/bin/db bx/bin/db-start:/bin/db-start \
  bx/bin/hostkey_rsa:/bin/hostkey_rsa bx/bin/hostkey_ed25519:/bin/hostkey_ed25519 init.real.bin:/sbin/init.real
python3 "$S/update_checks.py" db rootfs.gz flatkc.new hash_bin.new db.new fc.new

echo "[5] Ext3"
cp p1.ext3 p1.mod.ext3
"$S/write_ext3.sh" p1.mod.ext3 rootfs.gz sig.bin flatkc.new flatkc.chk.new \
  db.new fc.new hash_bin.new

echo "[6] Montage"
"$S/assemble.sh" dec.bin p1.mod.ext3 mod.out "$OUTER" trailer.bin "$ORIG"

echo "[7] Gegenprobe"
"$S/verify_all.sh" mod.out rootfs.new.cpio flatkc.new "$S/forticrack_8.0.3.py" "$PUB" p1.mod.ext3 dec.bin flatkc.orig
echo "fertig: $W/mod.out"
