# 05 – Repack-Workflow (reproduzierbar)

Voraussetzung: `build/p1.mod.ext3` und `build/trailer.bin`.
`dec.mod.bin` = Kopie von `decrypted.orig.bin`.

## 1. Partition einsetzen
python3 - <<'PY'
big = bytearray(open("/tmp/dec.mod.bin","rb").read())
e   = open("build/p1.mod.ext3","rb").read()
assert len(e) == 268435456
big[512:512+len(e)] = e
open("/tmp/dec.mod2.bin","wb").write(big)
PY

## 2. Verpacken
python3 scripts/fortipack.py /tmp/dec.mod2.bin /tmp/mod.out <32B-key> build/trailer.bin

## 3. Gegenprobe (muß „no diff" liefern)
python3 scripts/verify_roundtrip.py /tmp/mod.out /tmp/dec.mod2.bin

## Regeln
- Fensterstart 512 (hinter MBR), nie 0.
- ext3-Länge stets 268435456; P1 = 268435968.
- trailer.bin bleibt unverändert. Das ist keine Blockade: die Trailer-Signatur wird beim Boot nicht geprüft, `06` führt die frühere Annahme als widerlegt.

## Sackgassen
- decrypt_block nimmt nur 512 B -> blockweise aufrufen.
- gzip-Header nicht mit-entschlüsseln: erst gzip, dann XOR.
