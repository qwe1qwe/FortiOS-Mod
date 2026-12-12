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
cpio -i --to-stdout bin.tar.xz < rootfs.cpio > bin.tar.xz
debugfs -R "dump /.db db" p1.ext3
debugfs -R "dump /hash_bin.sha256 hash_bin.sha256" p1.ext3
~~~

Prüfung: `dec.bin` beginnt mit `0000000000000f00`, `rootfs.cpio` beginnt mit `070701`.

Vor jedem `debugfs`-Zugriff: `e2fsck -fn p1.ext3` muss still durchlaufen. Ein abgeschnittenes
oder halb geschriebenes Ext3 meldet nur `Bad magic number in super-block`, und `debugfs`
endet trotzdem mit `rc=0` — deshalb prüft `build.sh` die Dumps auf leere Dateien.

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

Reichweite: `.db` führt ausschließlich die Ext3-Dateien (`/flatkc`, `/rootfs.gz`,
`/datafs.tar.gz`, `/hash_bin.sha256`), `filechecksum` nur `/rootfs.gz` und `/flatkc`.
Die Binärpfade (`/sbin/init`, `/bin/init`, `/bin/init.shfla`) stehen allein in
`hash_bin.sha256` — `/sbin/init` und `/bin/init` liegen im Cpio, nicht im Ext3.

## 6. Montage und Gegenprobe

`assemble.sh`, dann:

~~~bash
# im workdir ausführen, nicht im Repo: die Hilfsdateien landen im cwd
scripts/verify_all.sh mod.out rootfs.new.cpio flatkc.new scripts/forticrack_8.0.3.py \
  own_pub.der p1.mod.ext3 dec.bin flatkc.orig
~~~

Der Aufruf entschlüsselt das Ergebnis selbst und prüft: Cpio-Hash, Kernel-Hash,
`flatkc`-Kopf (Cmdline, gzip-FNAME, gzip-Kopf), Klartextlänge 268435968, MBR gegen
`dec.bin[:512]`, Ext3 gegen `p1.mod.ext3`, Trailer gegen `dec.bin[-2334:]`, `rootfs.gz.chk`,
`flatkc.chk`, dazu die Mitgliedsprüfungen in `.db`, `filechecksum` und `hash_bin.sha256`.
Ein Lauf ohne `rc=0` ist ein Abbruchgrund.

## 7. Flash

TFTP, Menü `T`, Auswahl `R`. Konsole mitlesen. Rückfallebene: Slot `B`, Original-`.out`.

## `build.sh`

`scripts/build.sh <workdir> <own.key> <own_pub.der> <original.out>` erledigt ab Stufe 0 alles selbst:
Auspacken, Kernel-`gunzip`, Tarball-Member, Wrapper bauen, alle Patches, Prüfdateien,
Ext3, Montage, Gegenprobe. Voraussetzungen: `dec.bin`, `p1.ext3`, `trailer.bin`,
`rootfs.cpio` liegen im workdir, die Original-`.out` ist erreichbar, `scripts/rc4f` ist gebaut, der Pubkey hat 270 Byte.

`p1.ext3` muss ein vollständiger, unveränderter Abzug sein (268435456 Byte, `e2fsck -fn`
still). Ein gekürzter Abzug bricht in Stufe 0 ab. `bin.tar.xz` wird nicht aus dem Ext3
gedumpt, sondern aus dem Cpio geholt.

Bricht bei jeder fehlgeschlagenen Prüfung ab (`set -e` plus explizite Vergleiche).

## 8. Erprobter Durchlauf

2026-12-12, FortiGate 200F, Basis `FGT_200F-v8.0.3.F-build0253-FORTINET.out`, Grundlage
`chkpart.ext3` (Original):

| Datei | Größe | SHA256 |
|---|---|---|
| `mod.out` | 129032976 | `158a4d3dd89df591ce8a1dec0d6ee5a1585351c3a0a66472d6142da723485503` |
| `flatkc.new` | 3013016 | `5e13e702922a8471cc91e0781ed72548f2beba573308c0dceaf05489c1a967fd` |
| `rootfs.gz` | 99574537 | `f3f5ee048d7f5bc810e6b503ffb5813e5e14a3130ca5e7b489744d8076ab3962` |

`verify_all.sh` lief mit `rc=0`: alle zwölf Prüfungen grün, `e2fsck -fn p1.mod.ext3`
22 Dateien / 134879 von 262144 Blöcken, keine Meldung.

Das Bild ist mit 129 MB deutlich kleiner als `mod13.out` mit 227 MB. Grund ist allein die
Belegung: `part.ext3` hatte 232546 belegte KB, `chkpart.ext3` nur 134879. Der Verschlüssler
setzt den Keystream alle 512 Byte neu auf, deshalb komprimieren Nullbereiche stark. Die
Gegenprobe belegt Gleichheit von Ext3, MBR und Trailer, es fehlt nichts.

Fehler, die der Lauf erzwungen hat:

- `bin.tar.xz` kommt aus dem Cpio, nicht aus dem Ext3 (dort liegt sie nicht).
- `patch_init.py` akzeptiert `89c7` **und** bereits `31ff` — sonst scheitert der zweite Lauf.
- Der RC4-Rootfs-Schlüssel geht als Hex an `rc4f`, der Outer-Schlüssel als ASCII an `fortipack.py`.
- `build.sh` prüft die `debugfs`-Dumps auf leere Dateien, weil `debugfs` auch bei defektem
  Dateisystem mit `rc=0` endet.
