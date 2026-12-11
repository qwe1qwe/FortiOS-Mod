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

## 2026-12-11 – Korrekturrunde

- Trailer-These widerlegt: Mods werden geflasht, Trailer bleibt unverändert.
- `Wrong image for this model` = Gzip-`FNAME`, nicht Signatur.
- Echte Kette: Kernel-RSA → `.db`/`filechecksum` → `.db.x` (NOP `0x7399a2`) →
  `hash_bin.sha256` → `ramdisk_size` → Cpio-Padding → `ncfg_check_sysfile_integrity`
  (`89 c7` → `31 ff`) → `.shfla`-FNV.
- Shell-Wrapper unbrauchbar, statischer ELF-Wrapper mit `execv(init.real)` + Helferkind nötig.
- Journal-Korrektur: Maske `0x74dd20` ist **nicht** der RC4-Key (RC4-Key steht im Signaturblock `@0xE0`).
- Kernel ist x86-64, nicht ARM64.
- `rc4f.c` ersetzt langsames Python-RC4; Portierungsfehler (fehlendes `j=0`) dokumentiert.
- Doku 01–08 korrigiert, `09_pruefkette.md` ergänzt.
