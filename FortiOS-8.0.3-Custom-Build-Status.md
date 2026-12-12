> **Archivstand 2026-12-11.** Ursprungsdokument, teilweise überholt. Aktuell sind
> `README.md` (Status), `docs/09_pruefkette.md` (Prüfkette) und `docs/11_reproduktion.md`
> (Nachbau von Null). Die hier genannten Kandidaten `mod8.out`/`mod11.out` sind durch
> `mod.out` ersetzt.

# FortiOS 8.0.3 – Custom Build (FGT-200F) – Arbeitsstand

Stand: 2026-12-11, Build-Kandidat `mod8.out` in Arbeit (mod7 geflasht, Panic reproduziert)
Gerät: FortiGate 200F, BIOS 05000008, Basis 8.0.3 build0253 (Security Level 1, certified)
Ziel: eigenes Rootfs (statischer Init-Wrapper, Dropbear auf 2222, fester root-Hash) dauerhaft bootfähig machen

---

## 1. Verifikationskette (Erkenntnisse)

- Bootloader prüft `flatkc.chk` **nicht** mit dem eingebetteten Kernel-Key; `.chk`-Dateien sind mit einem
  anderen (Build-/BIOS-)Schlüssel signiert und gehen mit dem Kernel-Pubkey **nicht** auf.
- Der Kernel prüft `/data/rootfs.gz` über eine **JSON-Datenbank `/data/.db`** (SHA512 je Datei) –
  nicht per RSA. Meldung bei Abweichung: `signature mismatched for file: %s` (String @0x80746290).
- `.db` wird zusätzlich durch `/data/.db.x` (CMS SignedData, Fortinet-CA) abgesichert.
  Meldung bei Fehlschlag: `fos_ima: System Integrity check failed...` (@0x80745c58).
- `/data/hash_bin.sha256` enthält `<sha256>  <pfad>` für ausführbare Dateien; fehlt ein Eintrag:
  `Suspicious Executable File(...) is missing hash from pid_%d(%s)`.
- `/data/filechecksum` enthält CRC32 für `/rootfs.gz` und `/flatkc`.
- Der Kernel-Pubkey liegt XOR-verschleiert bei **0x74dc00** (288-Byte-Feld, 270-Byte-DER + Nullpadding),
  Seed bei **0x74dd20**. Wird im Code nicht direkt referenziert; nur `find_rsa` findet ihn.
- Die Rootfs-Signatur ist **kein** PKCS#1-v1.5-DigestInfo, sondern ein Raw-Block:
  `00 01 FF…FF 00 | sha256(Chiffretext) @0xA0 | 32 Nullbytes @0xC0 | RC4-Key @0xE0`,
  signiert mit `openssl rsautl -sign -raw`. `flatkc.chk` dagegen ist echtes
  `openssl dgst -sha256 -sign` über die ganze Datei.

## 2. Kernel-Patches

| Offset | Änderung | Zweck |
|---|---|---|
| 0x74dc00 | eigenes PKCS#1-DER (`own_pub.der`, 270 B) XOR mit Seed, Padding 270..288 = 0 | Signatur mit eigenem Key prüfbar |
| 0x7399a2 | `0f 85 57 04 00 00` → `90`×6 | CMS-Prüfung von `.db.x` überspringen |

Beides in `/tmp/kern3.bin`; Seed bei 0x74dd20 unverändert. Verifikation:
`dec[0x74dc00..0x74dd20]` == `own_pub.der` + 18 Nullbytes.

## 3. Init-Wrapper (Ursache der Panic)

- Version 1 forkte `init.real`, wartete per `waitpid` und kehrte aus `main` zurück.
  Sobald `init.real` bzw. das von ihm gestartete `/bin/init` endete, beendete sich **pid 1**
  → `Kernel panic - not syncing: Attempted to kill init!`.
- Version 2 (`s-init.new`, sha256 `c19950d9…`): fork → Kind wird Helfer (setsid, wartet auf `/bin/sh`,
  startet `/bin/db-start` und `/bin/sh` auf `/dev/ttyS0`, schläft endlos); Elternprozess
  `execv("/sbin/init.real")` → **init.real wird pid 1** und endet nie mehr.
- Statisch gelinkt (`musl-gcc -static -O2`), kein `INTERP`.

## 4. Image-Aufbau (entschlüsseltes `decrypted.bin`, 268 438 302 B)

- 0x000–0x1FF: 512-Byte-Prefix
- 0x200–…: ext3-Partition (1 KiB-Blöcke, 262 144 Blöcke, Magic `53ef` @0x638), endet bei P1 = 268 435 968
- P1–Ende: 2334-Byte-Trailer (`FIPS0101`, PUBLIC-KEY-Block, obfuskiert)

Ext3-Root (Inodes): `.db` 12, `datafs.tar.gz` 13 (+`.bak` Hardlink), `datafs.tar.gz.chk` 14,
`extract.flag` 15, `filechecksum` 16, `flatkc` 17, `flatkc.chk` 18, `hash_bin.sha256` 19,
`rootfs.gz` 20, `rootfs.gz.chk` 21, `.db.x` 22. Modus überall `0100444`, uid/gid 0.

Das Rootfs (`rootfs.gz`) ist ein **Cpio** (newc, 1554 Einträge, `TRAILER!!!` @0x9339280) und enthält
**kein** `/bin` – die Binaries liegen als `bin.tar.xz` (52 MB) im Cpio und werden beim Boot entpackt
(`/bin` ist danach u. a. `sh -> /bin/sysctl`, `db`, `db-start`, `hostkey_rsa`, `hostkey_ed25519`).
`flatkc` liegt **außerhalb** des Rootfs direkt im Ext3 (Block 25694, fragmentiert → nur über `debugfs`).

## 5. Schlüssel und Konstanten

- Outer-XOR: `e2PJ1SiPrELP0JthiSAY1CMem7Nn72zJ`
- FORT-RC4 (Rootfs): `c4074b3f5a0bb69b5a4f422f2fd5631eafb348b6a6acd4d2b72d488f5dcbe5fd`
- Kernel-XOR-Seed: `ccf2e3e9b3c2e7c4889cd489e5b5ba37403121d6b17cd2d8c1afaff73994fc5e`
- Eigenes Schlüsselpaar: `~/forti/own.key`, `~/forti/own_pub.der` (2048 Bit)
- root-Passwort: `feEFJKEFsjfkjwofw!33`
  Hash: `$6$7s/bySdWRikXtDyy$ihJ/yJ7MWiockPocTYuYZDhyMF/Vs5dr3FbcIVeNQpWVbXZd893aWxwEGyE0vR4Fz4rckODSs0x1a1kuLCjcr.`
  (wird von `db-start` in `/data/etc/shadow` geschrieben)

## 6. Werkzeuge

- `forticrack_8.0.3.py` – entschlüsseln, `find_rsa`, `rsa_open`, `fort_rc4` (Import via `importlib`)
- `fortipack.py` – `.out` packen (Header aus Original, Trailer als Argument)
- `debugfs`, `e2fsck -fn`, `openssl rsautl -sign -raw`, `pkeyutl -verifyrecover`
- Arbeitsverzeichnis: `/mnt/c/_Repos/FortiOS-Firmware/work8` (NTFS, kein `chmod`)

## 7. Reproduzierbarer Ablauf (Kurzform)

1. `decrypted.bin` aus Original-`.out` erzeugen (`forticrack`), `part.ext3` = `decrypted.bin[512:P1]`, Trailer separat
2. `kern3.bin` → `flatkc.mod3` (Header 0x200 + gzip, flg 0/mtime 0/XFL 2/OS 0xff) → `flatkc.chk.mod3` signieren
3. Cpio `p2.cpio` mit neuem `sbin/init` → `body2.gz` (Kopf `1f8b0800000000000203`, XFL 2, OS 3) →
   RC4 → Signaturblock → `rootfs2.gz`
4. `debugfs`-Durchgang: `flatkc`, `flatkc.chk`, `rootfs.gz`, `rootfs.gz.chk`, `hash_bin.sha256`, `.db`,
   `filechecksum` (jeweils `rm` → `write` → `sif 0100444`, uid/gid 0)
5. `e2fsck -fn`, Rückdumps gegen Hash vergleichen
6. `dec8.bin` = Prefix + `part.ext3` + Trailer; `fortipack.py dec8.bin mod8.out <outer-key> trailer.bin`
7. Gegenprobe mit `forticrack` (muss `sha verified` melden, Rootfs-Hash == Cpio-Hash)
8. Flashen per TFTP, Auswahl **R**

## 8. Offene Punkte

- [ ] `body2.gz` RC4-verschlüsseln, signieren, `rootfs2.gz` bauen
- [ ] Ext3-Dateien schreiben, `.db`/`filechecksum`/`hash_bin.sha256` nachziehen
- [ ] `mod8.out` packen und gegenprüfen, flashen
- [ ] Boot bis Login verifizieren; `ssh -p 2222 root@<ip>`
- [ ] `get system status` (build0253), Schreibtest `/data2`
- [ ] optional: `.db.x` selbst als CMS signieren statt Kernel-Patch

## 9. Fallstricke

- `k.dis`/objdump-Adressen sind **Fileoffsets**, keine VAs; VAs ergeben sich nur über Immediates
- Gzip-Kopf des Rootfs muss byte-identisch bleiben (flg 0, mtime 0, XFL 2, OS 3), sonst „Wrong image for this model"
- `debugfs`: `rm`/`write`/`sif` in **einem** Durchgang, sonst Inode-Wiederverwendung
- Signatur immer über den **Chiffretext**, nie über Klartext
- NTFS: `chmod` wirkungslos, große Dateien langsam, `/tmp` (3,9 GB tmpfs) läuft schnell voll
- Rettung: Backup-Slot `B` oder `F`+`T`; Konfig-Backup liegt per TFTP vor

## 10. Änderungslog

| Datum | Änderung |
|---|---|
| 2026-12-10 | Key-Patch nur in Analyse-Kopie → `signature mismatched`; Patch in `flatkc` nachgezogen |
| 2026-12-10 | `.db`/`filechecksum` als eigentliche Prüfquelle identifiziert, Werte aktualisiert |
| 2026-12-10 | CMS-Prüfung `.db.x` per NOP-Patch deaktiviert |
| 2026-12-10 | `hash_bin.sha256` um Wrapper/`init.real`/Dropbear/Hostkeys ergänzt |
| 2026-12-11 | Panic „Attempted to kill init" → Wrapper auf `execv(init.real)` + Helferkind umgebaut |

### 2026-12-11T00:05:47+01:00
- <was gemacht/erkannt wurde>

### 2026-12-11 – Userspace-Prüfung als letzter Blocker

- `mod8.out` gebaut und geflasht: Kernel-IMA, Resize, Formatierung und Scan laufen jetzt durch.
- Danach greift die Userspace-Prüfung in `/bin/init`:
  `WARNING: The build label mismatches with the signature verification result!`
  `Build label: GA, signature verification result: ERR` → `System file integrity init check failed!` → Shutdown.
- `init.real` (47 KB) ist nur ein Stub ohne diese Strings; die Prüfung sitzt in `/bin/init` (78 MB, PIE).
  String `System file integrity init check failed!` bei Fileoffset 0x339df94.
- Nächster Schritt: Referenz im Code finden, Abbruch-/Shutdown-Zweig entschärfen, danach `bin.tar.xz`,
  Cpio, Rootfs, Signatur, `.db`, `filechecksum` erneut durchziehen.

## 18. Verweis

Vollständige Doku: `Doku/FortiOS-8.0.3-Custom-Build-Komplettdoku.md`

### 2026-12-11 – .shfla-Prüfung gelöst, mod13 gebaut

- Prüfung lokalisiert: `/sbin/init.real`, Funktion `load_analysis` ab `0x3ef0`.
- Format entschlüsselt: Kopf mit Version 2, Textstart, Textlänge und FNV-1a-64
  (Startwert `0x14650fb0739d0383`) über das Textsegment; drei `jne` auf `0x41b0`.
- Prüfwert nach jedem Patch reproduzierbar (Abschnitt 18.4 der Komplettdoku).
- Build-Label: `exit(ncfg_check_sysfile_integrity(1))` → `89 c7` durch `31 ff` ersetzt (exit(0)).
- Wrapper: `argv[0]` von `-sh` auf `sh` korrigiert.
- Werkzeug `rc4f.c` gebaut; Portierungsfehler (`j=0;` fehlte) gefunden und gegen Klartext geprüft.
- `mod13.out` gebaut, alle Gegenproben grün (Rückdumps, `e2fsck -fn`, `forticrack` mit Cpio-Hash).
- Flashen steht aus, Gerät unterwegs.
