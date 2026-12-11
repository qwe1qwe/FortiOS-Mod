# 03 – Krypto-Kette

Drei Ebenen, teils bewiesen, teils offen.

## 1. gzip (außen) — bewiesen
Einfaches gzip-Member. Repack via `zlib.compressobj(9, DEFLATED, -15)` + CRC32 +
ISIZE, danach Trailer. Byte-Roundtrip identisch.

## 2. 512-Byte-Block-XOR — bewiesen
Bishop-Fox-Variante, Key `rc4.key` (32 B ASCII).
- decrypt: `x = ((prev ^ cb ^ key[ko]) - ko) & 0xFF`; `prev = cb`; `ko=(ko+1)&0x1F`; `prev=0xFF` je Block.
- encrypt (Inverse): `cb = prev ^ key[ko] ^ ((p + ko) & 0xFF)`; danach `prev = cb`.
Roundtrip gegen Originalfunktion war byte-identisch.

## 3. rootfs FGT-RC4 + RSA-SHA256 — bewiesen (innerer Layer)
`rootfs.gz` ist FORT-RC4 (FGT-Variante) verschlüsselt, 256-B-Signatur am Ende.
Der **Publickey** steckt XOR-kodiert in `flatkc` (`0x74dc00`, Maske `0x74dd20`). Der
**RC4-Key** steht dagegen im 256-Byte-Signaturblock am Ende von `rootfs.gz`, Feld `@0xE0`,
und wird erst durch RSA-Öffnen lesbar. Beides sind verschiedene Werte.

## Hashes / Integrity
- `filechecksum` im ext3: `CRC32` je Datei (Boot prüft das).
- FIPS-Trailer: RSA-Signaturblöcke gegen zwei PEM-Public-Keys (A/B). Offen — siehe `06`.

## Korrektur 2026-12-11

- Die Maske `0x74dd20` ist **nicht** der RC4-Key (frühere Journal-Notiz falsch).
- Der RSA-Teil ist keine Flash-Blockade. Der Bootloader prüft die Partition nicht;
  die Prüfungen sitzen im Kernel (`.db`, `.db.x`) und im Userspace.
- Lösung ohne privaten Fortinet-Key: eigenes Paar, Publickey im Kernelfeld `0x74dc00`
  ersetzen, alles mit dem eigenen Privatkey signieren. Siehe `09`.
