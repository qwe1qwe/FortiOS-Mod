# Journal

## 2026-12-09
- Format geklärt: .out = gzip( blockXOR(P1) ) + FIPS-Trailer. 512-B-"Pad" -> MBR korrigiert.
- ext4-Zwischenablage /opt/fw, weil mknod unter /mnt/c scheitert.
- cpio-Musterfehler (dev statt 'dev/*') behoben: 1120 Knoten.
- rootfs neu, in ext3 geschrieben (Inode+SHA-gleich).
- Repack + Gegenprobe match P1/no diff byte-exakt.
- Flash Mod -> Hänger Initializing firmware; Original 8.0.3 akzeptiert.
- Trailer: verkettete FIPS-Signatur (A/B), 16-B-Rest 58f36b4b.
- Doku angelegt.

## Offen
Signatur-Umgehung (Level 0 / flatkc). Rückfallebene vorhanden.

## 2026-12-09 (spaeter)
- flatkc war nur gzip (kernel_raw ab 1f8b), kein eigenes Format.
- find_rsa: XOR-Maske K[w:w+32] macht 270-B-Block zum DER; Maske IST der rc4_rootfs-Key.
- Extrahierer scripts/extract_flatkc_keys.py; DER valide (openssl 2048 bit), rc4_rootfs.key gesetzt.
- Alle Keys bis auf private nun in keys/.
