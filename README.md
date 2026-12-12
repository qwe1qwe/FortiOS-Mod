# FortiGate 200F – Firmware-Modding (v8.0.3)

Reverse-Engineering- und Repack-Projekt für ein FortiGate 200F im Labor.
Ziel: eigenes rootfs (Root-Shell auf serieller Konsole, Dropbear) in
`FGT_200F-v8.0.3.F-build0253-FORTINET.out` einpflanzen, korrekt versiegeln, flashen.

> **Status 2026-12-12:** Bootloader, Kernel-IMA und Userspace-Prüfung sind vollständig
> aufgerollt und umgangen. `mod.out` ist aus einer unveränderten Original-Basis
> vollständig nachgebaut (`docs/11`, Abschnitt 8) und hat alle zwölf Gegenproben
> bestanden — Ext3, MBR und Trailer byte-gleich, SHA256
> `158a4d3dd89df591ce8a1dec0d6ee5a1585351c3a0a66472d6142da723485503`.
> Offen ist allein der Flash des Mod-Images.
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
- Vollständiger Nachbau von Null aus `chkpart.ext3` bis `mod.out`, zwölf Gegenproben
  grün (`docs/11`, Abschnitt 8).
- Kernel-Key, `.db`, `.db.x`, `hash_bin.sha256`, `filechecksum`, `.shfla` — siehe `docs/09`.

## Nutzung

### 1. Voraussetzungen

~~~bash
sudo apt install -y e2fsprogs cpio xz-utils musl-tools openssl python3 xxd
gcc -O2 -o scripts/rc4f scripts/rc4f.c       # schnelles RC4 (nicht im Repo)
~~~

Arbeitsverzeichnis auf ext4 oder NTFS, **nicht** in `/tmp` (tmpfs, 3,9 GB — läuft voll).

### 2. Einmaliges Setup: Schlüsselpaar erzeugen

~~~bash
scripts/gen_own_key.sh work
# erzeugt work/own.key (privat) und work/own_pub.der (270 Byte, PKCS#1-DER)
~~~

Der private Key bleibt lokal und wird **nicht** eingecheckt. Der Pubkey muss exakt
270 Byte haben — `gen_own_key.sh` prüft das automatisch.

### 3. Original-Firmware vorbereiten

~~~bash
scripts/unpack.sh FGT_200F-v8.0.3.F-build0253-FORTINET.out work
# erzeugt im workdir: dec.bin, p1.ext3 (268 435 456 B), trailer.bin
~~~

Danach noch das Rootfs-Cpio aus dem Entschlüsselten ziehen:

~~~bash
cd work
python3 ../scripts/forticrack_8.0.3.py ../FGT_200F-v8.0.3.F-build0253-FORTINET.out FGT
gunzip -c out_FGT_200F-v8/rootfs.decrypted.gz > rootfs.cpio
~~~

Prüfung: `dec.bin` beginnt mit `0000000000000f00`, `rootfs.cpio` beginnt mit `070701`.

### 4. Mod-Image bauen (alles automatisch)

~~~bash
cd ..   # zurück ins Repo-Root
scripts/build.sh work work/own.key work/own_pub.der FGT_200F-v8.0.3.F-build0253-FORTINET.out
~~~

`build.sh` übernimmt ab hier alles: Kernel patchen und signieren, `init`-Wrapper bauen,
Cpio/Tarball neu packen, rootfs verschlüsseln und signieren, Prüfdateien nachziehen,
Ext3 schreiben, Image montieren, Gegenproben (`verify_all.sh`, 12 Prüfungen).
Bricht bei jeder fehlgeschlagenen Prüfung ab (`set -e`).

Ergebnis: `work/mod.out` — fertig zum Flashen.

### 5. Flashen

1. `mod.out` per TFTP auf das Gerät übertragen (Bootloader-Menü `T`).
2. Auswahl **`R`** (run without saving) — **niemals** `S` (sonst wird der Mod Default).
3. Konsole mitlesen. Ziel nach Boot:
   - Root-Shell auf `ttyS0` (seriell, kein Login nötig)
   - Dropbear auf Port 2222: `ssh -p 2222 root@<ip>` (Passwort aus `docs/10`)
   - `get system status` muss `build0253` zeigen

**Rückfallebene:** Slot `B` (inaktiver Slot) booten, oder `F`+`T` mit der Original-`.out`.

> Siehe auch `docs/07_boot_flash.md` für Menü-Details und `docs/11_reproduktion.md`
> für den vollständigen manuellen Durchlauf.

## Struktur

| Pfad | Inhalt |
|---|---|
| `docs/` | Analyse, Format, Krypto, Workflow, Signatur, Boot, Prüfkette, Roadmap |
| `scripts/` | Werkzeuge (unpack/decrypt/enc/fortipack/verify) — siehe `scripts/README.md` |
| `keys/` | Public Keys (Kernel + Trailer), keine Secrets |
| `notes/journal.md` | chronologisches Protokoll inkl. Sackgassen |
| `FortiOS-8.0.3-Custom-Build-*.md` | Archivstand 2026-12-11, überholt durch `docs/` |

## Disclaimer

Laborprojekt, keine Garantie. Vor jedem Mod-Flash Original-Rückfallebene sicherstellen.

Details siehe `docs/00_index.md`.
