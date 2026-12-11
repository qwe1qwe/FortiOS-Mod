# 06 – FIPS-Trailer & Signatur (historisch, gelöst)

## Struktur (2334 B, verkettete Signaturblöcke)
| Offset | Inhalt |
|--------|--------|
| 0x0000 | ABCDEFG_FIPS0101 + "1 2 127 451 256" + PEM-Key A, Block 256 B |
| 0x02f4 | "=l   1 256P" + Block 256 B |
| 0x0400 | ZYXWVUT_FIPS01001027 + ABCDEFG_FIPS0100 … + PEM-Key B |
| 0x0700 | "   1 256" + "@" + Block 256 B |
| 0x0814 | ZYXWVUT_FIPS01001027 + Block bis Ende |

Die 256-B-Blöcke sind verkettete RSA-Werte. Der 16-B-Rest 58f36b4b… ist Teil des
Schlussblocks, kein simpler Content-Hash.

## Überholte Aussage
> „Geändertes rootfs → Signaturen passen nicht → Wrong image / Hänger Initializing firmware.
> Ursache: FIPS-Trailer-Signatur über Partition 1."

Beides stimmt so nicht:

1. `Wrong image for this model` kommt aus dem **Gzip-`FNAME`**, nicht aus einer Signatur.
   Der Name muss byte-identisch `FG200F-8.00-FW-build0253-261125-patch03-F-260421` sein.
2. Der Trailer wird beim Mod **nicht angefasst** und blockiert nichts. `mod4`…`mod13`
   wurden mit unverändertem Trailer geflasht.

## Was tatsächlich blockte (Reihenfolge des Auftretens)
1. `Wrong image for this model` → Gzip-Header-Name.
2. `signature mismatched for file: /data/rootfs.gz` → Kernel-RSA und `.db` (SHA512).
3. `fos_ima: System Integrity check failed` → `.db.x` (CMS, Fortinet-CA).
4. `Suspicious Executable File … is missing hash` → `hash_bin.sha256`.
5. `Attempted to kill init` → PID 1 kehrte aus `main` zurück.
6. `RAMDISK: incomplete write` / `VFS: Unable to mount root fs` → `ramdisk_size` und Cpio-Padding.
7. `signature verification result: ERR` → `ncfg_check_sysfile_integrity`.
8. `.shfla does not match elf` → FNV-Prüfwert in `init.shfla`.

## Wege, die funktioniert haben
- Eigenes RSA-Paar, Publickey im Kernelfeld `0x74dc00` (XOR mit Seed `0x74dd20`).
- `.db.x`-Gate per sechs NOP bei `0x7399a2` überspringen.
- Alle Prüfwerte (`.db`, `filechecksum`, `hash_bin.sha256`, `.shfla`) nachziehen.

## Wege, die nicht nötig waren
- Bootloader Security-Level 0 (`U`). Geflasht wurde ausschließlich mit `R`.
- Trailer-Neusignatur. Es liegt kein privater Fortinet-Key vor, gebraucht wird er nicht.
