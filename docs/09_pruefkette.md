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
`ramdisk_size` 65536 → **262144**. Gesetzt werden beide Felder: `0x58` = Länge der Cmdline,
`0x04` = `0x5c` + Cmdline-Länge (empirisch, im Boot verifiziert). Ohne das: `RAMDISK: incomplete write` → `VFS: Unable to mount root fs`.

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

Der Kindprozess ruft `ncfg_check_sysfile_integrity(1)` und dann `exit(eax)`. Der Elternteil
prüft den Wait-Status mit `test %eax,%eax; jle` — **0 und negativ gelten als Fehler**.
`exit(0)` hilft also nicht, es muss **1** sein; `mov al,1` reicht nicht, weil `exit` den
Status in EDI nimmt und der Prüfaufruf EDI überschreibt.

`patch_init.py` schreibt deshalb ab `0x2d639d` elf Byte:

~~~
2d639d: bf 01 00 00 00        mov    $0x1,%edi
2d63a2: ff 15 68 db 4a 04    call   *0x44adb68(%rip)   # exit, um drei Byte verschoben
~~~

Der Versatz wurde von `0x44adb6b` auf `0x44adb68` korrigiert, weil `mov $0x1,%edi` fünf Byte
braucht. Die Reste der alten Elf-Byte-NOP-Füllung dekodieren weiter als NOP. Ein bereits
gepatchtes `init` wird erkannt und nicht erneut geschrieben.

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
`./rc4f <keyhex> <in> <out>`. Das Binary ist nicht eingecheckt —
vorher `gcc -O2 -o scripts/rc4f scripts/rc4f.c` bauen. Die Dateien in `keys/` sind roh; `rc4f` erwartet Hex, also `xxd -p -c 256
keys/rc4_rootfs.key`. `fortipack.py` nimmt dagegen den ASCII-String (`keys/rc4.key`) und
kodiert selbst.

**Achtung:** nach dem Key-Scheduling muss `j=0` gesetzt werden
(FGT-Variante); ohne das ist die Ausgabe falsch, der Roundtrip-Selbsttest aber grün.
Immer gegen bekanntes Klartextmaterial prüfen.

## 9. Schlüsselmaterial

| Wert | Wo |
|---|---|
| Outer-XOR `e2PJ1SiPrELP0JthiSAY1CMem7Nn72zJ` | `keys/rc4.key` |
| FORT-RC4 `c4074b3f…be5fd` | `keys/rc4_rootfs.key`, Quelle: Signaturblock `@0xE0` |
| Seed `ccf2e3e9…fc5e` | `flatkc` `@0x74dd20` |

Eigenes Paar (privater Teil bleibt lokal, nicht ins Repo):

~~~bash
openssl genrsa -out own.key 2048
openssl rsa -in own.key -RSAPublicKey_out -outform DER -out own_pub.der
ls -l own_pub.der            # muss exakt 270 Byte sein
openssl rsa -RSAPublicKey_in -in own_pub.der -modulus -noout > m1
openssl rsa -in own.key -modulus -noout > m2; cmp m1 m2 && echo modulus ok
~~~

PKCS#1 (`30 82 01 0a 02 82 01 01 00 …`), nicht SPKI. Länge 270 ist zwingend.

## 10. Wrapper `/sbin/init`

Statisch gelinkt, kein INTERP, `argv[0]="sh"` (nicht `-sh`, sonst Dispatcher-Fehler):

~~~c
static void on_tty(const char *p, char *const a[]){
  setsid(); int fd=open("/dev/ttyS0",O_RDWR);
  if(fd>=0){dup2(fd,0);dup2(fd,1);dup2(fd,2); if(fd>2) close(fd);}
  execv(p,a); _exit(127);
}
static void helper(void){
  struct stat st; setsid();
  for(;;){ if(stat("/bin/sh",&st)==0) break; sleep(1); }
  if(fork()==0){ char *a[]={"/bin/db-start",0}; on_tty("/bin/db-start",a); }
  if(fork()==0){ char *a[]={"sh",0}; on_tty("/bin/sh",a); }
  for(;;) sleep(3600);
}
int main(int argc, char **argv){
  if(fork()==0) helper();
  execv("/sbin/init.real", argv); _exit(127);
}
~~~

`musl-gcc -static -O2 -o s-init.new s-init.c`, Prüfung
`readelf -lW s-init.new | grep -ci interp` → `0`.

## 11. `bin.tar.xz`

Beide Dateien ersetzen: `./bin/init` (gepatcht) und `./bin/init.shfla` (neu gerechnet).
Größenfeld je Member anpassen, Reihenfolge und übrige Member unverändert, `xz -9`.

`bin.tar.xz` liegt als Cpio-Mitglied in `rootfs.gz`, nicht im Ext3:
`cpio -i --to-stdout bin.tar.xz < rootfs.cpio > bin.tar.xz`.
Gegenprobe: `tar -xJf … -O ./bin/init | sha256sum` == Hash der Quelldatei.

## 12. Dateien im Ext3

Alle mit Modus `0100444`, uid 0, gid 0, danach `sif <pfad> dtime 0`:

`flatkc`, `flatkc.chk`, `rootfs.gz`, `rootfs.gz.chk`, `.db`, `filechecksum`, `hash_bin.sha256`

- `.db`: Einträge `/rootfs.gz`, `/flatkc`, `/hash_bin.sha256` mit `time`, `size`, SHA512.
- `hash_bin.sha256`: Format `<sha256>` + **zwei Leerzeichen** + Pfad.
- `/datafs.tar.gz` bleibt unverändert und wird von `update_checks.py` nur durchgetragen.

## 13. Montage

~~~bash
python3 - <<'EOF'
d=open('decrypted.orig.bin','rb').read()
open('dec.out','wb').write(d[:512]+open('p1.mod.ext3','rb').read()+d[268435968:])
EOF
python3 scripts/fortipack.py dec.out mod.out <outer-key> build/trailer.bin <original.out>
~~~

MBR (512 B) und Trailer (2334 B) stammen unverändert aus dem Original.

## 14. Prüfliste vor dem Flash

| Prüfung | Erwartung |
|---|---|
| Pubkey-Roundtrip im Kernel | `dec == own_pub.der`, Padding null |
| `flatkc.chk` | `m[-32:] == sha256(datei)` |
| `rootfs`-Signatur | `sha True`, `rc4 True` |
| `cpio -it` | `rc=0` |
| gzip-Roundtrip | Ausgabe == Cpio |
| `e2fsck -fn` | keine Meldung |
| Rückdumps | hashgleich mit Quelle |
| `verify_all.sh` auf Ergebnis | `rc=0`, Ext3/MBR/Trailer gleich, Kopf unverändert |

## 15. Fallstricke

- `/tmp` ist ein tmpfs mit 3,9 GB; große Zwischenstände dort laufen schnell voll.
- NTFS: kein `chmod`, Rechte nur über `debugfs sif`.
- Gzip-Kopf des Rootfs byte-identisch halten: `1f8b0800000000000203`.
- `flatkc`: Header `0x200` aus dem Original übernehmen, gzip mit mtime 0 und XFL 2.
- `debugfs`: `rm`, `write`, `sif` in einem Durchgang.
- Nur mit `R` flashen. Rückfallebene: Slot B, Original-`.out` per TFTP.

## Reihenfolge beim Bau
Kernel patchen → `flatkc` packen → `.chk` signieren → `init` patchen → `.shfla` neu rechnen →
Tarball → Cpio → gzip → RC4 → Signatur → Prüfdateien → Ext3 → `e2fsck -fn` → Rückdumps →
packen → `forticrack`-Gegenprobe.
