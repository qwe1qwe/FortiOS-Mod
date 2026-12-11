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
Schlüssel/Publickey stecken XOR-kodiert in `flatkc`. Betrifft nur das rootfs **innerhalb**
der ext3; wird vom Repack korrekt nachgebildet, ist aber **nicht** die Flash-Blockade.

## Hashes / Integrity
- `filechecksum` im ext3: `CRC32` je Datei (Boot prüft das).
- FIPS-Trailer: RSA-Signaturblöcke gegen zwei PEM-Public-Keys (A/B). Offen — siehe `06`.

## Offen
Gültige Signatur über die geänderte Partition ohne privaten Fortinet-Key.
