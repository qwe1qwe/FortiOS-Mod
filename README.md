# FortiGate 200F – Firmware-Modding (v8.0.3)

Reverse-Engineering- und Repack-Projekt für ein FortiGate 200F im Labor.
Ziel: eigenes rootfs (Root-Shell auf serieller Konsole, Dropbear) in
`FGT_200F-v8.0.3.F-build0253-FORTINET.out` einpflanzen, korrekt versiegeln, flashen.

> **Status 2026-12-11:** Der Flash funktioniert. Bootloader, Kernel-IMA und die
> Userspace-Prüfung sind vollständig aufgerollt und umgangen. Offen ist nur noch
> der letzte Boot-Schritt (`mod13.out` gebaut, Flash steht aus).
>
> Die frühere Annahme „FIPS-Trailer-Signatur blockt" ist **widerlegt** — der Trailer
> bleibt unverändert, geflasht wird trotzdem. Siehe `docs/06`.

## Prüfkette (gelöst)

| Stufe | Mechanik | Umgehung |
|---|---|---|
| Bootloader, Modell | Gzip-`FNAME` muss die Modellkennung tragen | Header byte-identisch halten |
| Kernel, Rootfs-RSA | Raw-Block über Chiffretext, Pubkey `0x74dc00` | eigenes Schlüsselpaar einsetzen |
| Kernel, IMA | `/data/.db` (SHA512), `/filechecksum` (CRC32) | Werte nachziehen |
| Kernel, CMS | `/data/.db.x`, Fortinet-CA | NOP bei `0x7399a2` |
| Kernel, Ramdisk | `ramdisk_size` im `flatkc`-Header | 65536 → 262144 |
| Userspace, Label | `ncfg_check_sysfile_integrity` | `89 c7` → `31 ff` |
| Userspace, Shuffle | FNV-1a-64 in `init.shfla` | Prüfwert neu rechnen |

Vollständig mit Offsets: `docs/09_pruefkette.md`.

## Format (kurz)

`.out` = **ein** gzip-Member über `P1 = 268435968` Byte (512-B-MBR + 256 MiB ext3),
darunter **512-Byte-Block-XOR** (Bishop-Fox, `prev`=Chiffratbyte, `prev=0xFF` je Block).
Danach 2334-B-FIPS-Trailer (Public-Keys + RSA-Signaturblöcke, unverändert).

## Was byte-bewiesen funktioniert

- Entpacken/Entschlüsseln, ext3 via `debugfs`, rootfs neu (FGT-RC4 + gzip), Rückeinbau.
- Repack: XOR-Inverse + gzip + Trailer; Gegenprobe `no diff` gegen `dec.mod.bin`.
- Flashen per TFTP mit `R`, Boot bis zur Userspace-Prüfung.
- Kernel-Key, `.db`, `.db.x`, `hash_bin.sha256`, `filechecksum`, `.shfla` — siehe `docs/09`.

## Struktur

| Pfad | Inhalt |
|---|---|
| `docs/` | Analyse, Format, Krypto, Workflow, Signatur, Boot, Prüfkette, Roadmap |
| `scripts/` | Werkzeuge (unpack/decrypt/enc/fortipack/verify) |
| `keys/` | Public Keys (Kernel + Trailer) |
| `notes/journal.md` | chronologisches Protokoll inkl. Sackgassen |

## Disclaimer

Laborprojekt, keine Garantie. Vor jedem Mod-Flash Original-Rückfallebene sicherstellen.

Details siehe `docs/00_index.md`.
