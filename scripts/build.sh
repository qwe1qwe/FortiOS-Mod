#!/bin/sh
# Gesamtablauf. Nutzung: build.sh <workdir> <own.key> <own_pub.der>
# Erwartet im workdir: dec.bin p1.ext3 trailer.bin kern.bin init.bin init.shfla
#                      bin.tar.xz rootfs.cpio db hash_bin.sha256
set -e
W=${1:?workdir}; KEY=${2:?own.key}; PUB=${3:?own_pub.der}
cd "$W"
S=$(cd "$(dirname "$0")" && pwd)
RC4=$(cat ../keys/rc4_rootfs.key)

echo "[1] Kernel"; python3 "$S/patch_kernel.py" kern.bin "$PUB" kern2.bin
python3 "$S/patch_cmdline.py" ../flatkc.mod.orig ramdisk_size=65536 ramdisk_size=262144 kc.base
python3 "$S/pack_flatkc.py" kc.base kern2.bin flatkc.new
openssl dgst -sha256 -sign "$KEY" -out flatkc.chk.new flatkc.new

echo "[2] init"; python3 "$S/patch_init.py" init.bin init.shfla init.new init.shfla.new
python3 "$S/rebuild_tar.py" bin.tar.xz bin.new.tar.xz ./bin/init:init.new ./bin/init.shfla:init.shfla.new

echo "[3] rootfs"; python3 "$S/rebuild_cpio.py" rootfs.cpio rootfs.new.cpio bin.tar.xz:bin.new.tar.xz sbin/init:s-init.new
python3 "$S/pack_body.py" rootfs.new.cpio body.gz
"$S/sign_rootfs.sh" body.gz "$KEY" "$RC4" rootfs.gz

echo "[4] Pruefdateien"; python3 "$S/update_checks.py" db rootfs.gz flatkc.new hash_bin.sha256 db.new fc.new

echo "[5] Ext3"; cp p1.ext3 p1.mod.ext3
"$S/write_ext3.sh" p1.mod.ext3 rootfs.gz sig.bin flatkc.new flatkc.chk.new db.new fc.new hash_bin.sha256

echo "[6] Montage"; "$S/assemble.sh" dec.bin p1.mod.ext3 mod.out "$(cat ../keys/rc4.key)" trailer.bin
echo "fertig: $W/mod.out"
