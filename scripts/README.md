# scripts/

| Datei | Zweck |
|---|---|
| `forticrack_8.0.3.py` | kompletter Entschlüsseler: Outer-XOR, ext3-Dump, `find_rsa`, `rsa_open`, `fort_rc4` |
| `unpack.sh`, `decrypt_body.py`, `enc_body.py` | äußere Ebene entpacken/packen |
| `fortipack.py`, `verify_roundtrip.py` | `.out` packen, Roundtrip prüfen |
| `extract_flatkc_keys.py` | Pubkey und RC4-Key aus `flatkc` ziehen |
| `rc4f.c` | schneller FORT-RC4 (`gcc -O2 -o rc4f rc4f.c`) |
| `patch_kernel.py` | eigener Pubkey `0x74dc00`, Gate `0x7399a2` NOPen |
| `patch_init.py` | `89 c7` → `31 ff`, `.shfla`-Hash neu |
| `fnv_shfla.py` | nur Hash neu rechnen |
| `rebuild_tar.py`, `rebuild_cpio.py` | Member ersetzen, Größenfelder, Padding |
| `update_checks.py` | `.db` und `filechecksum` nachziehen |
| `write_ext3.sh` | Ext3-Dateien schreiben, `e2fsck` |
| `assemble.sh` | MBR + Ext3 + Trailer, packen |
| `verify_all.sh` | Gegenproben: Cpio-Hash, Kernel, `flatkc`-Kopf, Klartextlaenge, MBR, Ext3, Trailer, beide `.chk`, Prüfdateien |
| `gen_own_key.sh`, `patch_cmdline.py`, `pack_flatkc.py`, `pack_body.py`, `sign_rootfs.sh`, `update_hashbin.py`, `build.sh` | restliche Bauschritte |
| `s-init.c`, `db-start` | Quellen für `/sbin/init` und `/bin/db-start` |

Alle Pfade sind Argumente; die Skripte ändern nichts am Original.

## Herkunft

`forticrack_8.0.3.py` leitet sich von [BishopFox/forticrack](https://github.com/BishopFox/forticrack)
ab; der Dateikopf nennt zusätzlich `hacefresko/forticrack_v8`. Für 8.0.3 stark verändert:
andere XOR-Variante, Gzip-Kopf-Behandlung, `find_rsa`, `rsa_open`, `fort_rc4`. Im Original
steht keine Lizenzangabe — vor Weitergabe prüfen.

## rc4f

`rc4f` ist kompiliert und steht in `.gitignore`. Einmalig bauen:
`gcc -O2 -o scripts/rc4f scripts/rc4f.c`
