# 09 – Vollständige Prüfkette mit Offsets

Stand 2026-12-11. Reihenfolge = Reihenfolge des Auftretens beim Boot.

## 1. Bootloader: Modell
Gzip-`FNAME` muss `FG200F-8.00-FW-build0253-261125-patch03-F-260421` sein (59 Byte).
Sonst `Wrong image for this model`. Header beim Packen aus dem Original übernehmen.

## 2. Kernel: Rootfs-RSA
- Pubkey-Feld `0x74dc00` (288 B: 270 B PKCS#1-DER + 18 B Null), Maske `0x74dd20`.
- Schreiben: `field[i] = der[i] ^ seed[i & 0x1F]`, Rest null.
- Signaturblock (256 B): `00 01 | FF… | 00 @0x9F | sha256(Chiffretext) @0xA0 | 32×00 @0xC0 | RC4-Key @0xE0`,
  signiert mit `openssl rsautl -sign -raw`. Gehasht wird der **Chiffretext**.
- `flatkc.chk`: PKCS#1-v1.5 über die ganze Datei (`openssl dgst -sha256 -sign`).

## 3. Kernel: IMA
- `/data/.db`: JSON, je Datei `path`, `time`, `size`, `digests[].SHA512`.
- `/filechecksum`: `/rootfs.gz,CRC32,0x…` und `/flatkc,CRC32,0x…`.
- `/data/.db.x`: CMS-SignedData der Fortinet-CA. Gate bei `0x7399a2`
  (`0f 85 57 04 00 00`) → sechs `90`.
- `/data/hash_bin.sha256`: `<sha256>  <pfad>` für alle ausführbaren Dateien, u. a.
  `/sbin/init`, `/sbin/init.real`, `/bin/init`, `/bin/init.shfla`, `/bin/db`, `/bin/db-start`,
  `/bin/hostkey_rsa`, `/bin/hostkey_ed25519`.

## 4. Kernel: Ramdisk
`identify_ramdisk_image` kennt nur romfs/cramfs/minix/ext2; Cpio läuft in einen Fallback mit
`BLKGETSIZE/2`. Header `flatkc`: `0x04` = Cmdline-Länge, `0x58` = Längenfeld, `0x5c` = Cmdline.
`ramdisk_size` 65536 → **262144**. Ohne das: `RAMDISK: incomplete write` → `VFS: Unable to mount root fs`.

## 5. Cpio
`newc`, 4-Byte-Ausrichtung **nach** den Daten, `TRAILER!!!` als eigener Eintrag.
Padding vor den Daten erzeugt einen Abbruch mitten in der Liste.

## 6. Userspace: Build-Label
`/bin/init` bei `0x2d6392`:

~~~
2d6392: mov $0x1,%edi
2d6397: call ncfg_check_sysfile_integrity
2d639d: mov %eax,%edi
2d639f: call exit
~~~

`89 c7` → **`31 ff`** (`xor %edi,%edi`) = immer `exit(0)`.
`mov al,1` reicht nicht, weil `exit` den Status in EDI nimmt.

## 7. Userspace: `.shfla`
`/sbin/init.real`, `load_analysis` ab `0x3ef0`. Kopf der `init.shfla` (0x28 B):
Version 2, Zähler, Textstart `0x10`, Textlänge `0x18`, Prüfwert `0x20`.
Drei `jne` auf `0x41b0` (`0x3f89`, `0x3f9d`, `0x3ff6`).

Prüfwert = FNV-1a-64 mit Startwert `0x14650fb0739d0383`, Primzahl `0x100000001b3`,
über `init[0x2d0310 … +0x2f79531]`. Nach jedem Patch neu rechnen:

~~~python
M=(1<<64)-1; B=0x14650fb0739d0383; P=0x100000001b3
def fnv(b,h=B):
    for x in b: h=((h^x)*P)&M
    return h
sh[0x20:0x28]=fnv(init[0x2d0310:0x2d0310+0x2f79531]).to_bytes(8,'little')
~~~

Die Blockbytes stehen nicht in der `.shfla`; ein Byte-Patch in `init` überlebt, nur der
Prüfwert muss stimmen. `.shfla`-Struktur: 24-B-Sätze `{off,size,ptr}`, dann 16-B-Sätze
`{marke,off}`, dann 64-B-Symbolsätze.

## 8. Werkzeug
`fort_rc4` in Python ist für 99 MB zu langsam. `rc4f.c` (`gcc -O2`) ersetzt es:
`./rc4f <keyhex> <in> <out>`. **Achtung:** nach dem Key-Scheduling muss `j=0` gesetzt werden
(FGT-Variante); ohne das ist die Ausgabe falsch, der Roundtrip-Selbsttest aber grün.
Immer gegen bekanntes Klartextmaterial prüfen.

## Reihenfolge beim Bau
Kernel patchen → `flatkc` packen → `.chk` signieren → `init` patchen → `.shfla` neu rechnen →
Tarball → Cpio → gzip → RC4 → Signatur → Prüfdateien → Ext3 → `e2fsck -fn` → Rückdumps →
packen → `forticrack`-Gegenprobe.
