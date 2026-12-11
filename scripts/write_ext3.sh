#!/bin/sh
# Ext3-Dateien schreiben. Nutzung: write_ext3.sh ext3 rootfs rootfs.chk flatkc flatkc.chk db fc hb
set -e
E=$1; shift
for p in "$@"; do [ -f "$p" ] || { echo "fehlt: $p"; exit 1; }; done
R=$PWD
cat > cmds.txt <<C
rm /rootfs.gz
write "$R/$1" /rootfs.gz
sif /rootfs.gz mode 0100444
sif /rootfs.gz uid 0
sif /rootfs.gz gid 0
rm /rootfs.gz.chk
write "$R/$2" /rootfs.gz.chk
sif /rootfs.gz.chk mode 0100444
sif /rootfs.gz.chk uid 0
sif /rootfs.gz.chk gid 0
rm /flatkc
write "$R/$3" /flatkc
sif /flatkc mode 0100444
sif /flatkc uid 0
sif /flatkc gid 0
rm /flatkc.chk
write "$R/$4" /flatkc.chk
sif /flatkc.chk mode 0100444
sif /flatkc.chk uid 0
sif /flatkc.chk gid 0
rm /.db
write "$R/$5" /.db
sif /.db mode 0100444
sif /.db uid 0
sif /.db gid 0
rm /filechecksum
write "$R/$6" /filechecksum
sif /filechecksum mode 0100444
sif /filechecksum uid 0
sif /filechecksum gid 0
rm /hash_bin.sha256
write "$R/$7" /hash_bin.sha256
sif /hash_bin.sha256 mode 0100444
sif /hash_bin.sha256 uid 0
sif /hash_bin.sha256 gid 0
C
debugfs -w -f cmds.txt "$E"
for f in rootfs.gz rootfs.gz.chk flatkc flatkc.chk .db filechecksum hash_bin.sha256; do
  debugfs -w -R "sif /$f dtime 0" "$E" >/dev/null 2>&1
done
e2fsck -fy "$E" >/dev/null; e2fsck -fn "$E"
echo "ext3 geschrieben und geprueft"
