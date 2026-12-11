#!/bin/sh
# Gegenproben. Nutzung: verify_all.sh out.out cpio flatkc werkzeug
set -e
OUT=$1; CPIO=$2; FK=$3; FC=$4
rm -rf out_check
python3 "$FC" "$OUT" FGT >/dev/null
gunzip -c out_check/rootfs.decrypted.gz | sha256sum | cut -d' ' -f1 > h1
sha256sum "$CPIO" | cut -d' ' -f1 > h2
cmp h1 h2 && echo "cpio-hash gleich"
sha256sum out_check/flatkc "$FK" | cut -d' ' -f1 | uniq | wc -l | grep -q 1 && echo "kernel gleich"
xxd -l 16 out_check/rootfs.decrypted.gz | grep -q '1f8b' && echo "gzip-kopf ok"
