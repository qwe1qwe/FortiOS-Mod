# 11 – Reproduktion von Null

Kompletter Durchlauf. Reihenfolge ist bindend, jede Stufe hat eine Prüfung.

## Voraussetzungen

~~~bash
sudo apt install -y e2fsprogs cpio xz-utils musl-tools openssl python3 xxd
pip3 install --user --break-system-packages numpy
gcc -O2 -o scripts/rc4f scripts/rc4f.c
~~~

Arbeitsverzeichnis auf ext4 oder NTFS, **nicht** in `/tmp` (tmpfs, 3,9 GB).

## 1. Entpacken

~~~bash
scripts/unpack.sh FGT_200F-v8.0.3.F-build0253-FORTINET.out work
cd work
python3 ../scripts/forticrack_8.0.3.py ../FGT_200F-v8.0.3.F-build0253-FORTINET.out FGT
gunzip -c out_FGT_200F-v8/rootfs.decrypted.gz > rootfs.cpio
debugfs -R "dump /flatkc flatkc.orig" p1.ext3
debugfs -R "dump /bin.tar.xz bin.tar.xz" p1.ext3 2>/dev/null || true
debugfs -R "dump /.db db" p1.ext3
debugfs -R "dump /hash_bin.sha256 hash_bin.sha256" p1.ext3
~~~

Prüfung: `dec.bin` beginnt mit `0000000000000f00`, `rootfs.cpio` beginnt mit `070701`.

## 2. Schlüssel

~~~bash
../scripts/gen_own_key.sh .
~~~

Prüfung: `own_pub.der` genau 270 Byte.

## 3. Kernel

~~~bash
cp flatkc.orig flatkc.mod.orig
python3 ../scripts/patch_kernel.py <kern.bin> own_pub.der kern2.bin
~~~

`kern.bin` ist `flatkc` nach `gunzip` ab Offset `0x200`. Danach `patch_cmdline.py`,
`pack_flatkc.py`, `.chk` signieren — siehe `build.sh` Stufe 1.

## 4. Rootfs

`init` und `init.shfla` aus `bin.tar.xz` ziehen, `patch_init.py`, `rebuild_tar.py`,
`rebuild_cpio.py` (Member `sbin/init` mit `s-init.new`), `pack_body.py`, `sign_rootfs.sh`.

Prüfung: `fc.rsa_open` → `sha True`, `rc4 True`; `cpio -it` → `rc=0`.

## 5. Prüfdateien und Ext3

`update_checks.py`, `update_hashbin.py`, `write_ext3.sh`.
Prüfung: `e2fsck -fn` still, Rückdumps hashgleich.

## 6. Montage und Gegenprobe

`assemble.sh`, dann `verify_all.sh` (Cpio-Hash, Kernel-Hash, gzip-Kopf) und
`forticrack` auf das Ergebnis — `sha verified`.

## 7. Flash

TFTP, Menü `T`, Auswahl `R`. Konsole mitlesen. Rückfallebene: Slot `B`, Original-`.out`.

## `build.sh`

`scripts/build.sh <workdir> <own.key> <own_pub.der> <original.out>` erledigt ab Stufe 0 alles selbst:
Auspacken, Kernel-`gunzip`, Tarball-Member, Wrapper bauen, alle Patches, Prüfdateien,
Ext3, Montage, Gegenprobe. Voraussetzungen: `dec.bin`, `p1.ext3`, `trailer.bin`,
`rootfs.cpio` liegen im workdir, die Original-`.out` ist erreichbar, `scripts/rc4f` ist gebaut, der Pubkey hat 270 Byte.

Bricht bei jeder fehlgeschlagenen Prüfung ab (`set -e` plus explizite Vergleiche).
