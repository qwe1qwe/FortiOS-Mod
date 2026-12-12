> **Archivstand 2026-12-11.** Ursprungsdokument, teilweise überholt. Aktuell sind
> `README.md` (Status), `docs/09_pruefkette.md` (Prüfkette) und `docs/11_reproduktion.md`
> (Nachbau von Null). Die hier genannten Kandidaten `mod8.out`/`mod11.out` sind durch
> `mod.out` ersetzt.

# FortiOS 8.0.3 – Custom Build auf FortiGate 200F
## Vollständige technische Dokumentation

Stand: 2026-12-11
Autor: julian (Ausführung), Venice (Analyse/Anleitung)
Arbeitsstand: `mod11.out` gebaut, geflasht; Boot erreicht die Userspace-Prüfung, blockiert an der
`.shfla`-Bindung von `/bin/init`.

> Diese Datei beschreibt die komplette Kette von der Original-Firmware bis zum geflashten
> Custom-Image, inklusive aller Werkzeuge, Installationen, Schlüsselherkünfte, Offsets und
> Fehlschläge. Sie ist so geschrieben, dass der Build aus dem Originalzustand reproduzierbar ist.

---

## Inhaltsverzeichnis

1. Ziel und Umfang
2. Gerät, Ausgangszustand, Rettungswege
3. Verzeichnisse, Namensschema, Artefakte
4. Werkzeuge und Installationen
5. Formate: `.out`, XOR, Gzip, Ext3, Trailer
6. Schlüssel und Konstanten (Herkunft)
7. Der eigene Schlüssel im Kernel
8. Die Verifikationskette im Detail
9. Offset- und Adresstabellen
10. Build-Ablauf Schritt für Schritt
11. Gegenproben
12. Flashen und Erstzugriff
13. Fehlerkatalog
14. Fallstricke und Regeln
15. Aktueller Stand, Blocker, offene Punkte
16. Änderungslog
17. Anhang

---

## 1. Ziel und Umfang

Ziel ist ein dauerhaft bootfähiges, eigenes FortiOS-8.0.3-Image für ein FortiGate 200F mit:

- eigenem statischen `/sbin/init`-Wrapper (startet `init.real`, hält PID 1 am Leben, öffnet
  eine Root-Shell auf `/dev/ttyS0`, startet Dropbear),
- eigenem Dropbear auf Port 2222, `0.0.0.0`, statisch gelinkt, Hostkeys fest in `/bin`,
- fest hinterlegtem root-Passwort-Hash,
- eigenem RSA-Schlüsselpaar im Kernel, damit alle RSA-Signaturen selbst erzeugt werden können.

Umfang: Outer-Layer, Ext3-Partition, Kernel (`flatkc`), Rootfs-Cpio (`rootfs.gz`), `bin.tar.xz`,
die Prüfdateien `/.db`, `/.db.x`, `/filechecksum`, `/hash_bin.sha256` sowie die Trailer- und
Signaturstrukturen. Nicht im Umfang: Bootloader selbst, BIOS, FPGA/CPLD.

## 2. Gerät, Ausgangszustand, Rettungswege

| Merkmal | Wert |
|---|---|
| Modell | FortiGate 200F |
| Seriennummer | FG200FT921901805 |
| BIOS | 05000008 |
| Auslieferung | FortiOS 7.2.6 build1575 |
| Aktuell geflasht | 8.0.3 build0253 (Security Level 1, certified) |
| Blockgeräte | sda1 = `/data`, sda2 = inaktiver Slot, sda3 = `/data2` |
| Zugang | serielle Konsole, Bootloader-Menü, TFTP über VLAN30 / Port 2 |
| Konfig-Backup | per TFTP gesichert |

Rettungswege, in dieser Reihenfolge:

1. Bootloader-Menü → Slot `B` (inaktiver Slot) booten.
2. Bootloader-Menü → `F` (Format) + `T` (TFTP-Restore) mit der Original-`.out`.
3. Serielle Konsole bleibt während des gesamten Vorgangs verbunden.

Regel: geflasht wird ausschließlich mit `R` (run without saving). Ein `S` würde den Kandidaten
zum Default machen und den Rückweg verschlechtern.

## 3. Verzeichnisse, Namensschema, Artefakte

| Pfad | Zweck |
|---|---|
| `/mnt/c/_Repos/FortiOS-Firmware` | Projektwurzel (NTFS-Mount aus WSL) |
| `…/work8` | Bauverzeichnis, alle Zwischenstände |
| `…/build` | abgelegte `.out`-Kandidaten (`mod4.out` … `mod11.out`) |
| `…/Doku` | diese Doku, `artefakte.sha256` |
| `~/forti` | Analyse: `own.key`, `own_pub.der`, `flatkc.mod*`, `k.dis`, `kernel.elf` |

NTFS-Eigenheit: `chmod` wirkt nicht, Dateien sind immer 0777. Rechte werden ausschließlich über
`debugfs sif` im Image gesetzt.

Namensschema:

- `part.ext3` – Ext3-Partition aus `decrypted.bin` (512 … P1)
- `p1.ext3`, `p2.cpio`, `p3.cpio`, `p4.cpio` – Rootfs-Cpio-Generationen (trotz `.ext3`-Endung Cpio!)
- `body*.gz`, `enc*.bin`, `msg*.bin`, `sig*.bin`, `rootfs*.gz` – Rootfs-Kette
- `flatkc.mod*`, `flatkc.chk.mod*` – Kernel-Kandidaten
- `db*.new`, `fc*.new`, `hb*.new` – Prüfdateien
- `dec*.bin`, `mod*.out` – zusammengesetzte bzw. gepackte Images

## 4. Werkzeuge und Installationen

~~~bash
sudo apt update
sudo apt install -y e2fsprogs cpio fakeroot musl-tools python3-pip openssl xxd file
pip3 install --user --break-system-packages vmlinux-to-elf
~~~

| Werkzeug | Zweck |
|---|---|
| `forticrack_8.0.3.py` | Outer-XOR/Gzip/RC4 entschlüsseln, `find_rsa`, `rsa_open`, `fort_rc4` |
| `fortipack.py` | Image packen (Original-Header + Trailer) |
| `debugfs` | Dateien im Ext3 lesen/schreiben, Rechte setzen (`rm`, `write`, `dump`, `sif`) |
| `e2fsck -fy` / `-fn` | Reparieren / Prüfen |
| `cpio` | Cpio lesen, prüfen (`-it`), entpacken |
| `fakeroot` | Cpio mit uid/gid 0 bauen |
| `musl-gcc` | statische Binaries (Wrapper, Dropbear) |
| `openssl` | RSA erzeugen, `rsautl -sign -raw`, `dgst -sign`, `pkeyutl -verifyrecover` |
| `vmlinux-to-elf` | `flatkc` → `kernel.elf` mit Symbolen für Disassembly |
| `rc4f.c` (`gcc -O2 -o rc4f`) | Rootfs-RC4, schnell; ersetzt `fort_rc4` |
| `objdump`, `readelf`, `nm`, `strings`, `xxd` | Analyse |

Hinweise:

- `pip3 install` scheitert an PEP 668 → `--break-system-packages` und `--user` nötig.
- `vmlinux-to-elf` landet in `~/.local/bin`.
- `openssl rsautl` ist deprecated, funktioniert aber; Alternative `pkeyutl` mit
  `-pkeyopt rsa_padding_mode:none`.
- Dropbear wird aus dem Quelltext mit `musl-gcc -static -no-pie` und den mitgelieferten
  `libtomcrypt`/`libtommath` gebaut; `strip` danach.

## 5. Formate

### 5.1 `.out` (äußere Ebene)

- Gzip-Strom mit `FNAME`-Feld. Der Dateiname im Header ist die Modell-/Buildkennung:
  `FG200F-8.00-FW-build0253-261125-patch03-F-260421`.
- Weicht der Name ab → Bootloader: `Wrong image for this model.`
- Der komplette Gzip-Strom (Header **und** Daten) ist zusätzlich mit dem Outer-XOR
  (`e2PJ1SiPrELP0JthiSAY1CMem7Nn72zJ`) verschlüsselt.
- Am Ende stehen 2334 Byte Trailer, ebenfalls obfuskiert, mit `FIPS0101`, Public-Key-Block und
  einer Prüfsumme über den Gzip-Bereich.

### 5.2 Entschlüsseltes Image

- `0x000–0x1FF` – 512-Byte-Prefix (MBR-artig)
- `0x200–P1` – Ext3-Partition, 1 KiB-Blöcke, 262 144 Blöcke, Magic `53ef` bei `0x638`
- `P1` (= 268 435 968) – Beginn des 2334-Byte-Trailers
- Gesamtgröße `decrypted.bin`: 268 438 302 Byte

### 5.3 Ext3-Wurzel

| Inode | Name | Modus |
|---|---|---|
| 12 | `.db` | 0100444 |
| 13 | `datafs.tar.gz` (+`.bak` Hardlink) | 0100444 |
| 14 | `datafs.tar.gz.chk` | 0100444 |
| 15 | `extract.flag` | 0100444 |
| 16 | `filechecksum` | 0100444 |
| 17 | `flatkc` | 0100444 |
| 18 | `flatkc.chk` | 0100444 |
| 19 | `hash_bin.sha256` | 0100444 |
| 20 | `rootfs.gz` | 0100444 |
| 21 | `rootfs.gz.chk` | 0100444 |
| 22 | `.db.x` | 0100444 |

`flatkc` liegt fragmentiert ab Block 25694 → ausschließlich über `debugfs` adressierbar.

### 5.4 Rootfs

- Cpio `newc`, 1554 Einträge, Abschluss `TRAILER!!!` (Original bei `0x9339280`).
- Enthält **kein** `/bin`. Die Binaries liegen als `bin.tar.xz` (52 035 640 Byte, 252 Mitglieder)
  im Cpio und werden beim Boot entpackt. `/bin` entsteht erst dadurch.
- Cpio-Padding: 4-Byte-Ausrichtung **nach** den Daten, Terminator `TRAILER!!!` in eigenem Eintrag.
- Gzip-Kopf muss `1f 8b 08 00 00 00 00 00 02 03` sein (flg 0, mtime 0, XFL 2, OS 3).

### 5.5 Signaturblock `rootfs.gz`

256 Byte, Raw-RSA (kein DigestInfo):

~~~
00 01 | FF × 157 | 00 @0x9F | sha256(Chiffretext) @0xA0 | 32 × 00 @0xC0 | RC4-Key @0xE0
~~~

Signiert mit `openssl rsautl -sign -raw`. Gehasht wird immer der **Chiffretext**.

### 5.6 `flatkc.chk`

Echte PKCS#1-v1.5-Signatur über die **ganze** Datei:
`openssl dgst -sha256 -sign own.key -out flatkc.chk.mod flatkc.mod`.

## 6. Schlüssel und Konstanten

| Konstante | Wert | Herkunft |
|---|---|---|
| Outer-XOR | `e2PJ1SiPrELP0JthiSAY1CMem7Nn72zJ` | 32-Byte-ASCII-Schlüssel des äußeren Layers, aus dem Trailer/Public-Key-Block, per Known-Plaintext gegen den Gzip-Kopf rückgerechnet; in `forticrack` hinterlegt |
| FORT-RC4 | `c4074b3f5a0bb69b5a4f422f2fd5631eafb348b6a6acd4d2b72d488f5dcbe5fd` | Feld `@0xE0` des Original-Signaturblocks von `rootfs.gz`, mit dem Fortinet-Pubkey über `rsa_open` lesbar; identisch in `build/rc4.key` |
| Kernel-XOR-Seed | `ccf2e3e9b3c2e7c4889cd489e5b5ba37403121d6b17cd2d8c1afaff73994fc5e` | 32 Byte `@0x74dd20`, Maske für den Pubkey-Block |
| Eigener Privatkey | `~/forti/own.key` | `openssl genrsa 2048` |
| Eigener Pubkey | `~/forti/own_pub.der` | `openssl rsa -RSAPublicKey_out -outform DER`, **270 Byte** |
| root-Passwort | `feEFJKEFsjfkjwofw!33` | Klartext, von `db-start` gehasht nach `/data/etc/shadow` |
| root-Hash | `$6$7s/bySdWRikXtDyy$ihJ/yJ7MWiockPocTYuYZDhyMF/Vs5dr3FbcIVeNQpWVbXZd893aWxwEGyE0vR4Fz4rckODSs0x1a1kuLCjcr.` | SHA-512-crypt |

Der Pubkey ist **PKCS#1** (`30 82 01 0a 02 82 01 01 00 …`), nicht SPKI — `find_rsa` sucht genau
diese Sequenz. Länge zwingend 270 Byte.

## 7. Der eigene Schlüssel im Kernel

- Feld: 288 Byte ab `0x74dc00` (270 Byte DER + 18 Byte Nullpadding).
- Seed: 32 Byte ab `0x74dd20`, unverändert.
- Schreibvorgang: `field[i] = der[i] ^ seed[i & 0x1F]`, danach `field[270..288] = 0`.
- Der Pubkey wird im Code nicht direkt referenziert; nur `find_rsa` findet ihn.

Gegenprobe (Pflicht, vor jedem Weiterbau):

~~~
dec = bytes(kern[0x74dc00+i] ^ seed[i % 32] for i in range(270))
assert dec == own_pub.der
assert kern[0x74dd0e:0x74dd20] == bytes(18)
assert kern[0x74dd20:0x74dd40] == seed
~~~

## 8. Die Verifikationskette

Von außen nach innen; jede Stufe wurde einzeln aufgerollt.

1. **Bootloader – Modell** – Gzip-`FNAME` muss die Modellkennung tragen.
2. **Bootloader – `flatkc.chk`** – wird mit einem anderen (Build-)Schlüssel geprüft als dem
   Kernel-Key; deshalb neu signiert.
3. **Kernel – Rootfs-RSA** – Raw-Block über den Chiffretext, Pubkey `@0x74dc00`.
   Meldung bei Abweichung: `signature mismatched for file: /data/rootfs.gz`.
4. **Kernel – IMA-Datenbank** – `/data/.db` (JSON, SHA512 je Datei). Abweichung → gleiche Meldung.
5. **Kernel – CMS** – `/data/.db.x` (SignedData, Fortinet-CA) → `fos_ima: System Integrity check
   failed`. Gate bei `0x7399a2` per NOP übersprungen.
6. **Kernel – Ramdisk** – `identify_ramdisk_image` kennt nur romfs/cramfs/minix/ext2; Cpio läuft in
   einen Fallback mit `BLKGETSIZE/2`. Zu kleines `ramdisk_size` → `RAMDISK: incomplete write` →
   `VFS: Unable to mount root fs`.
7. **Userspace – `/bin/init`** – Build-Label gegen Signaturergebnis, danach Integritätsprüfung,
   danach die `.shfla`-Bindung.

Reihenfolge der Meldungen im Fehlerfall:

~~~
WARNING: The build label mismatches with the signature verification result!
Build label: GA, signature verification result: ERR
System file integrity init check failed!
[load_analysis:394] .shfla does not match elf
Failed to shuffle init
→ Shutdown
~~~

## 9. Offset- und Adresstabellen

### Kernel (`/tmp/kern2.bin`, Basis VA `0x80100000`, Datei-Offset = VA − 0x80100000)

| Offset | Inhalt |
|---|---|
| `0x74dc00` | Pubkey-Feld (288 B, XOR mit Seed) |
| `0x74dd20` | XOR-Seed |
| `0x7399a2` | CMS-Gate `0f 85 57 04 00 00` → `90`×6 |
| `0x7224ee`, `0x7225a1`, `0x7227ac`, `0x72279f` | `identify_ramdisk_image` |
| `0x72224d` | Schreib-Wrapper |
| `0x722279` | Meldung `mov $0xffffffff8072fed8,%rdi` |
| `0x62feda` | String `RAMDISK: incomplete write` (VA `0x8072feda`) |
| `0x6c1060` | Zeiger auf die DB-Auswertung (`mov $0xffffffff807c1060,%rdx`) |
| `0x52edd0` | `mov $0xffffffff8074dd20,%rdi` (Seed-Zugriff) |

Header von `flatkc`: `0x04` = Länge der Kernel-Cmdline, `0x58` = Längenfeld,
`0x5C…` = Cmdline, `0x200` = Beginn des Gzip-Stroms.

### `/bin/init` (PIE, 78 MB)

| Offset | Inhalt |
|---|---|
| `0x2d4d40` | Statusauswerter |
| `0x2d6342` | Meldung Build-Label |
| `0x2d639d` | `89 c7` → `b0 01` |
| `0x2d60b1` | Shutdown-Pfad |
| `0x339df94` | String `System file integrity init check failed!` |
| `0x339de80` | benachbarte Meldungen (Build-Label-Block) |

### Rootfs-Original

| Offset | Inhalt |
|---|---|
| `0x9339280` | `TRAILER!!!` |
| — | 1554 Cpio-Einträge, `bin.tar.xz` 52 035 640 B / 252 Mitglieder |
| — | `init.shfla` 35 007 544 B |

## 10. Build-Ablauf

Jeder Schritt: Zweck, Befehl, Prüfung. Abbruch bei fehlgeschlagener Prüfung.

### Schritt 1 – Original entschlüsseln

Zweck: Klartext-Image und Schlüssel bereitstellen.

~~~bash
cd ~/forti
python3 /mnt/c/_Repos/FortiOS-Firmware/forticrack_8.0.3.py \
  /mnt/c/_Repos/FortiOS-Firmware/FGT_200F-v8.0.3.F-build0253-FORTINET.out FGT
~~~

Prüfung: `out_FGT_200F-v8/` existiert, `rootfs.decrypted.gz` beginnt mit `1f 8b 08`.

### Schritt 2 – Zerlegen

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8
python3 - <<'EOF'
d=open('/home/julian/forti/out_FGT_200F-v8/decrypted.bin','rb').read()
P1=268435968
open('part.ext3','wb').write(d[512:P1])
open('trailer.bin','wb').write(d[P1:])
print(len(d), P1-512, len(d)-P1)
EOF
~~~

Prüfung: `part.ext3` = 268 435 456 Byte, `trailer.bin` = 2334 Byte, `dumpe2fs -h part.ext3` zeigt
1 KiB-Blöcke und 262 144 Blöcke.

### Schritt 3 – Eigenes Schlüsselpaar

~~~bash
openssl genrsa -out ~/forti/own.key 2048
openssl rsa -in ~/forti/own.key -RSAPublicKey_out -outform DER -out ~/forti/own_pub.der
ls -l ~/forti/own_pub.der    # muss 270 sein
~~~

Prüfung: genau 270 Byte, `openssl rsa -RSAPublicKey_in -in own_pub.der -noout -text` läuft durch,
Modulus identisch zu `own.key`.

### Schritt 4 – Kernel patchen

~~~bash
cd ~/forti && python3 - <<'EOF'
seed=bytes.fromhex('ccf2e3e9b3c2e7c4889cd489e5b5ba37403121d6b17cd2d8c1afaff73994fc5e')
a=bytearray(open('/tmp/kern.bin','rb').read())
own=open('own_pub.der','rb').read()
assert len(own)==270
for i in range(288):
    a[0x74dc00+i]=(own[i] if i<270 else 0) ^ seed[i%32]
assert a[0x7399a2:0x7399a8]==bytes.fromhex('0f8557040000')
a[0x7399a2:0x7399a8]=b'\x90'*6
open('/tmp/kern3.bin','wb').write(a)
EOF
~~~

Prüfung: Roundtrip `dec == own_pub.der`, Padding null, Seed unberührt, `0x7399a2` = `90`×6.

### Schritt 5 – `ramdisk_size`

~~~bash
cd ~/forti && python3 - <<'EOF'
d=bytearray(open('flatkc.mod3','rb').read())
L=int.from_bytes(d[0x58:0x5c],'little')
cmd=bytes(d[0x5c:0x5c+L]).replace(b'ramdisk_size=65536', b'ramdisk_size=262144')
d[0x5c:0x200]=cmd+b'\0'*(0x200-0x5c-len(cmd))
d[0x58:0x5c]=len(cmd).to_bytes(4,'little')
d[0x04:0x08]=(0x5c+len(cmd)).to_bytes(4,'little')
open('flatkc.mod4','wb').write(d)
EOF
~~~

Prüfung: Gzip-Strom ab `0x200` byte-identisch, `zlib`-Roundtrip == `kern3.bin`.

### Schritt 6 – Kernel packen und signieren

~~~bash
cd ~/forti && python3 - <<'EOF'
import gzip,io
orig=open('flatkc.mod','rb').read(); k=open('/tmp/kern3.bin','rb').read()
buf=io.BytesIO()
g=gzip.GzipFile(filename='',mode='wb',fileobj=buf,mtime=0,compresslevel=9); g.write(k); g.close()
open('flatkc.mod4','wb').write(orig[:0x200]+buf.getvalue())
EOF
openssl dgst -sha256 -sign ~/forti/own.key -out ~/forti/flatkc.chk.mod4 ~/forti/flatkc.mod4
openssl pkeyutl -verifyrecover -pubin -inkey ~/forti/own_pub.der -in ~/forti/flatkc.chk.mod4 \
  -pkeyopt rsa_padding_mode:pkcs1 -out /tmp/m4.bin
python3 -c "import hashlib;m=open('/tmp/m4.bin','rb').read();print(m[19:51]==hashlib.sha256(open('/home/julian/forti/flatkc.mod4','rb').read()).digest())"
~~~

Prüfung: `True`.

### Schritt 7 – Rootfs entpacken und Wrapper einsetzen

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8
rm -rf /tmp/rt2 && mkdir /tmp/rt2 && cd /tmp/rt2 && cpio -idm --quiet < /mnt/c/_Repos/FortiOS-Firmware/work8/p1.ext3
cat > s-init.c <<'EOF'
#include <unistd.h>
#include <sys/stat.h>
#include <fcntl.h>
static void on_tty(const char *p, char *const a[]){
  setsid(); int fd=open("/dev/ttyS0",O_RDWR);
  if(fd>=0){dup2(fd,0);dup2(fd,1);dup2(fd,2); if(fd>2) close(fd);}
  execv(p,a); _exit(127);
}
static void helper(void){
  struct stat st; setsid();
  for(;;){ if(stat("/bin/sh",&st)==0) break; sleep(1); }
  if(fork()==0){ char *a[]={"/bin/db-start",0}; on_tty("/bin/db-start",a); }
  if(fork()==0){ char *a[]={"-sh",0}; on_tty("/bin/sh",a); }
  for(;;) sleep(3600);
}
int main(int argc, char **argv){
  if(fork()==0) helper();
  execv("/sbin/init.real", argv); _exit(127);
}
EOF
musl-gcc -static -O2 -o s-init.new s-init.c
install -m 0555 s-init.new /tmp/rt2/sbin/init
~~~

Prüfung: `readelf -lW s-init.new | grep -i interp` liefert nichts (statisch, kein INTERP).

### Schritt 8 – `bin.tar.xz` neu bauen

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8
python3 - <<'EOF'
d=bytearray(open('init.bin','rb').read()); o=0x2d639d
assert d[o:o+2]==bytes.fromhex('89c7')
d[o:o+2]=bytes.fromhex('b001')
open('init2.bin','wb').write(d)
EOF
python3 - <<'EOF'
import tarfile,io
new=open('init2.bin','rb').read()
src=tarfile.open('bin.mod.tar.xz','r:xz'); dst=tarfile.open('bin3.tar.xz','w:xz',preset=9)
for ti in src.getmembers():
    f=src.extractfile(ti) if ti.isreg() else None
    if ti.name=='./bin/init': ti.size=len(new); dst.addfile(ti, io.BytesIO(new))
    elif f is not None: dst.addfile(ti, f)
    else: dst.addfile(ti)
src.close(); dst.close()
EOF
tar -xJf bin3.tar.xz -O ./bin/init | sha256sum
~~~

Prüfung: Hash == Hash von `init2.bin`.

### Schritt 9 – Cpio neu bauen

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && python3 - <<'EOF'
import hashlib
d=open('p2.cpio','rb').read(); new=open('bin3.tar.xz','rb').read()
out=bytearray(); i=0; hit=0
while True:
    assert d[i:i+6]==b'070701'
    f=[int(d[i+6+j*8:i+14+j*8],16) for j in range(13)]
    ns,size=f[11],f[6]; name=d[i+110:i+110+ns-1].decode('latin1')
    hdr=bytearray(d[i:i+110]); off=(i+110+ns+3)&~3; data=d[off:off+size]
    if name=='bin.tar.xz': data=new; hit+=1; hdr[54:62]=b'%08X'%len(new)
    out+=hdr+d[i+110:i+110+ns]
    out+=b'\0'*((4-(len(out)%4))%4)
    out+=data
    out+=b'\0'*((4-(len(out)%4))%4)
    i=(off+size+3)&~3
    if name=='TRAILER!!!': break
assert hit==1
open('p4.cpio','wb').write(out)
EOF
cpio -it < p4.cpio > /dev/null; echo "rc=$?"
~~~

Prüfung: `rc=0`; Nachrechnen muss exakt auf Dateiende laufen.

### Schritt 10 – Gzip mit festem Kopf

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && python3 - <<'EOF'
import gzip,io,zlib
cp=open('p4.cpio','rb').read()
buf=io.BytesIO(); g=gzip.GzipFile(filename='',mode='wb',fileobj=buf,mtime=0,compresslevel=9)
g.write(cp); g.close()
gz=bytearray(buf.getvalue()); gz[9]=0x03; gz=bytes(gz)
assert gz[:10]==bytes.fromhex('1f8b0800000000000203')
assert zlib.decompressobj(31).decompress(gz)==cp
open('body4.gz','wb').write(gz)
EOF
~~~

### Schritt 11 – RC4, Nachricht, Signatur

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && python3 - <<'EOF'
import importlib.util,hashlib
s=importlib.util.spec_from_file_location('fc','/mnt/c/_Repos/FortiOS-Firmware/forticrack_8.0.3.py')
fc=importlib.util.module_from_spec(s); s.loader.exec_module(fc)
key=bytes.fromhex('c4074b3f5a0bb69b5a4f422f2fd5631eafb348b6a6acd4d2b72d488f5dcbe5fd')
enc=fc.fort_rc4(key,open('body4.gz','rb').read(),'FGT')
open('enc4.bin','wb').write(enc)
m=bytearray(256); m[0]=0; m[1]=1; m[2:0x9f]=b'\xff'*157; m[0x9f]=0
m[0xa0:0xc0]=hashlib.sha256(enc).digest(); m[0xc0:0xe0]=bytes(32); m[0xe0:0x100]=key
open('msg4.bin','wb').write(bytes(m))
EOF
openssl rsautl -sign -raw -inkey ~/forti/own.key -in msg4.bin -out sig4.bin
cat enc4.bin sig4.bin > rootfs4.gz
~~~

Prüfung: `rsa_open` gegen `own_pub.der` → `sha True`, `rc4 True`, `fort_rc4(...)[:4] == 1f8b0800`.

### Schritt 12 – Prüfdateien nachziehen

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && python3 - <<'EOF'
import re,hashlib,zlib,json
rf=open('rootfs4.gz','rb').read(); fk=open('flatkc4.new','rb').read()
hb=open('hb4.new','rb').read()
db=open('db6.new').read(); now="/2026-12-11 01:20:00.000000000 +0000"
def upd(txt,path,data):
    p=re.compile(r'("path": "'+re.escape(path)+r'",\n"time": ")[^"]*("\,\n"size": )\d+(,\n"digests": \[\n\{\n"algorithm": "SHA512",\n"digest": ")[0-9a-f]{128}')
    t,n=p.subn(lambda m:m.group(1)+now+m.group(2)+str(len(data))+m.group(3)+hashlib.sha512(data).hexdigest(),txt)
    assert n==1,path
    return t
db=upd(db,'/rootfs.gz',rf); db=upd(db,'/flatkc',fk); db=upd(db,'/hash_bin.sha256',hb)
open('db7.new','w').write(db); json.load(open('db7.new'))
open('fc6.new','w').write("/rootfs.gz,CRC32,0x%08x\n/flatkc,CRC32,0x%08x\n"%(zlib.crc32(rf)&0xffffffff, zlib.crc32(fk)&0xffffffff))
EOF
~~~

`hash_bin.sha256`-Format: `<sha256>  <pfad>`, je Zeile. Enthält u. a. `/sbin/init`,
`/sbin/init.real`, `/bin/db`, `/bin/db-start`, `/bin/hostkey_rsa`, `/bin/hostkey_ed25519`.

### Schritt 13 – Ext3 schreiben

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && cat > cmds8.txt <<'EOF'
rm /rootfs.gz
write /mnt/c/_Repos/FortiOS-Firmware/work8/rootfs4.gz /rootfs.gz
sif /rootfs.gz mode 0100444
sif /rootfs.gz uid 0
sif /rootfs.gz gid 0
rm /flatkc
write /mnt/c/_Repos/FortiOS-Firmware/work8/flatkc4.new /flatkc
sif /flatkc mode 0100444
sif /flatkc uid 0
sif /flatkc gid 0
rm /flatkc.chk
write /mnt/c/_Repos/FortiOS-Firmware/work8/flatkc.chk4.new /flatkc.chk
sif /flatkc.chk mode 0100444
sif /flatkc.chk uid 0
sif /flatkc.chk gid 0
rm /.db
write /mnt/c/_Repos/FortiOS-Firmware/work8/db7.new /.db
sif /.db mode 0100444
sif /.db uid 0
sif /.db gid 0
rm /filechecksum
write /mnt/c/_Repos/FortiOS-Firmware/work8/fc6.new /filechecksum
sif /filechecksum mode 0100444
sif /filechecksum uid 0
sif /filechecksum gid 0
EOF
debugfs -w -f cmds8.txt part.ext3
debugfs -w -R "sif /rootfs.gz dtime 0" part.ext3
debugfs -w -R "sif /flatkc dtime 0" part.ext3
e2fsck -fy part.ext3
e2fsck -fn part.ext3
~~~

Prüfung: `e2fsck -fn` ohne Meldung, Rückdumps aller fünf Dateien hashgleich mit den Quelldateien,
`/lost+found` leer.

### Schritt 14 – Zusammensetzen und packen

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && python3 - <<'EOF'
d=open('/home/julian/forti/out_FGT_200F-v8/decrypted.bin','rb').read()
p=open('part.ext3','rb').read(); t=open('trailer.bin','rb').read()
open('dec11.bin','wb').write(d[:512]+p+t)
assert len(d[:512]+p+t)==len(d)
EOF
cd /mnt/c/_Repos/FortiOS-Firmware && python3 fortipack.py work8/dec11.bin work8/mod11.out e2PJ1SiPrELP0JthiSAY1CMem7Nn72zJ work8/trailer.bin
~~~

Prüfung: erste 59 Byte identisch mit dem Original, Trailer identisch, Größe plausibel.

### Schritt 15 – Gegenprobe

~~~bash
cd /mnt/c/_Repos/FortiOS-Firmware/work8 && python3 ../forticrack_8.0.3.py mod11.out FGT
gunzip -c out_mod11/rootfs.decrypted.gz | sha256sum
sha256sum p4.cpio out_mod11/flatkc flatkc4.new
xxd -l 16 out_mod11/rootfs.decrypted.gz
~~~

Prüfung: `sha verified`, Cpio-Hash == `p4.cpio`, Kernel-Hash == `flatkc4.new`, Kopf `1f8b0800`.

## 11. Gegenproben (Übersicht)

| Prüfung | Erwartung |
|---|---|
| Pubkey-Roundtrip im Kernel | `dec == own_pub.der`, Padding null |
| `flatkc.chk` verifizieren | `m[19:51] == sha256(datei)` |
| `rootfs`-Signatur verifizieren | `sha True`, `rc4 True` |
| Cpio `cpio -it` | `rc=0` |
| Gzip-Roundtrip | `zlib`-Ausgabe == Cpio |
| `e2fsck -fn` | keine Meldung |
| Rückdumps | hashgleich mit Quelle |
| `forticrack` auf Ergebnis | `sha verified` |

## 12. Flashen und Erstzugriff

~~~bash
cp mod11.out ../build/
sudo ss -ulpn | grep ':69'     # TFTP muss laufen
~~~

Bootloader: TFTP-Server und -Datei setzen, Image übertragen, Menüpunkt **`R`**.
Danach Konsole beobachten. Ziel nach Erfolg:

~~~bash
ssh -p 2222 root@<ip>          # Passwort: feEFJKEFsjfkjwofw!33
get system status              # erwartet: build0253
touch /data2/probe && sync     # Schreibtest
~~~

## 13. Fehlerkatalog

| # | Symptom | Ursache | Behebung |
|---|---|---|---|
| 1 | `signature mismatched for file: /data/rootfs.gz` | Key-Patch nur in der Analyse-Kopie, Kernel entschlüsselte mit Fortinet-Modulus | Patch in `flatkc` einbauen, Roundtrip prüfen |
| 2 | `fos_ima: System Integrity check failed` | `.db.x`-CMS-Prüfung | sechs NOP bei `0x7399a2` |
| 3 | `Suspicious Executable File … is missing hash` | Eintrag in `hash_bin.sha256` fehlte | `init`, `init.real`, `db`, `db-start`, beide Hostkeys ergänzen, `.db` nachziehen |
| 4 | `Kernel panic … Attempted to kill init` | PID 1 kehrte aus `main` zurück | `execv(init.real)` + endlos schlafendes Helferkind |
| 5 | `signature verification result: ERR` | Build-Label-Prüfung in `/bin/init` | `89 c7` → `b0 01` bei `0x2d639d` |
| 6 | `RAMDISK: incomplete write (15127 != 18854)`, `VFS: Unable to mount root fs` | `ramdisk_size` zu klein | Header `0x04`/`0x58` auf 262144 |
| 7 | `VFS: Unable to mount root fs` trotz Größe | Cpio-Padding vor statt nach den Daten | Padding nach dem Anhängen berechnen, `cpio -it` prüfen |
| 8 | `e2fsck`: `Inode 20 in use but dtime set` | `write` ohne `sif dtime 0` | `sif dtime 0`, dann `e2fsck -fy` |
| 9 | `cmds.txt: No such file` | Heredoc nicht ausgeführt | Datei neu anlegen, `debugfs -w -f` |
| 10 | `objdump`-Adressen ohne Kommentar | 16-Bit-Prolog, Fehlausrichtung | ab `0x100000` bzw. über `kernel.elf` disassemblieren |
| 11 | `invalid hex literal` | `0x806c0xxx` als Literal | konkreten Wert einsetzen |
| 12 | `pip3 install` blockiert | PEP 668 | `--user --break-system-packages` |
| 13 | `grep 8072feda` leer | Referenz zeigt auf `0x8072fed8` (Printk-Level davor) | richtige Adresse verwenden |
| 14 | `[load_analysis:394] .shfla does not match elf` | Byte-Patch invalidiert die `.shfla`-Bindung | FNV in `.shfla` neu rechnen, siehe 18.4 |
| 15 | `signature verification result: ERR` trotz Patch | `mov al,1` setzt EDI nicht | `31 ff` statt `b0 01` |
| 16 | `rc4f` liefert falsche Ausgabe, Selbsttest grün | fehlendes `j=0;` nach Key-Scheduling | Zeile ergänzen, gegen Klartext prüfen |
| 17 | `debugfs`: `File not found by ext2_lookup` | `rm` lief, `write` scheiterte an fehlender Quelldatei | Quelldateien vorher erzeugen |

## 14. Fallstricke und Regeln

- Signiert wird **immer der Chiffretext**, nie der Klartext.
- Gzip-Kopf des Rootfs byte-identisch halten, sonst `Wrong image for this model`.
- `debugfs`: `rm`, `write`, `sif` in **einem** Durchgang, sonst Inode-Wiederverwendung.
- Nach jedem `write` auf eine zuvor gelöschte Inode: `sif dtime 0`, sonst `e2fsck`-Meckern.
- NTFS: kein `chmod`, langsame große Dateien; `/tmp` (3,9 GB tmpfs) läuft schnell voll.
- `k.dis`-Adressen sind Fileoffsets; VAs nur über Immediates oder `kernel.elf`.
- Immer `R` flashen, nie `S`.
- Vor jedem Flashen: Rückdumps, `e2fsck -fn`, `forticrack`-Gegenprobe.
- Abbruch bei jeder fehlgeschlagenen Prüfung.

## 15. Aktueller Stand, Blocker, offene Punkte

Erreicht: Kernel-Key, CMS-Gate, `ramdisk_size`, Cpio-Padding, Wrapper, `hash_bin.sha256`, `.db`,
`filechecksum`, `flatkc.chk` — alles gelöst, `mod11.out` gebaut und geflasht. Der Boot läuft durch
Kernel-IMA, Resize, Formatierung und Scan.

Blocker: `/bin/init` prüft sich gegen `/bin/init.shfla`. Unser 2-Byte-Patch macht die Prüfung
inkonsistent. Die Meldungen liegen **nicht** in `init.bin` und **nicht** im Tarball; die Meldung ist
wahrscheinlich zusammengesetzt (`"%s does not match elf"`).

Nächste Schritte:

1. Strings im Kernel (`/tmp/kern2.bin`) und im Rootfs (Libs, Loader) suchen.
2. Fundstelle disassemblieren, Fehlerzweig auf Erfolg patchen (analog CMS-Gate) **oder**
   `init.shfla` zum gepatchten `init` neu erzeugen.
3. Danach die Kette ab Schritt 9 erneut, `mod12.out`.
4. Boot bis Login, `ssh -p 2222`, `get system status`, Schreibtest `/data2`.
5. Optional: `.db.x` selbst als CMS signieren statt Kernel-Patch.

## 16. Änderungslog

| Datum | Änderung |
|---|---|
| 2026-12-10 | Key-Patch nur in Analyse-Kopie → `signature mismatched`, Patch in `flatkc` nachgezogen |
| 2026-12-10 | `.db`/`filechecksum` als Prüfquelle identifiziert, Werte aktualisiert |
| 2026-12-10 | CMS-Prüfung `.db.x` per NOP deaktiviert |
| 2026-12-10 | `hash_bin.sha256` um Wrapper, `init.real`, Dropbear, Hostkeys ergänzt |
| 2026-12-11 | Panic `Attempted to kill init` → Wrapper auf `execv` + Helferkind |
| 2026-12-11 | `ramdisk_size` 65536 → 262144 |
| 2026-12-11 | Cpio-Padding-Bug behoben |
| 2026-12-11 | Build-Label-Patch `0x2d639d` |
| 2026-12-11 | `.shfla`-Prüfung als letzter Blocker identifiziert |

## 17. Anhang

### Abkürzungen

- P1 – Partitionsgrenze `268435968`
- IMA – Integrity Measurement Architecture
- CMS – Cryptographic Message Syntax (SignedData)
- Cpio `newc` – ASCII-Cpio-Format `070701`
- DER – Distinguished Encoding Rules

### Hash-Inventar

`Doku/artefakte.sha256` enthält die Hashes von `s-init.new`, `p2.cpio`, `body2.gz`, `flatkc.mod3`,
`flatkc.chk.mod3`. Weitere Kandidaten gehören bei jedem Bau ergänzt.

### Referenzen

- `forticrack_8.0.3.py`, `fortipack.py` (Projektwurzel)
- `Doku/FortiOS-8.0.3-Custom-Build-Status.md` (älterer Stand, laufend ergänzt)

---

## 18. Nachtrag 2026-12-11: die `.shfla`-Prüfung

### 18.1 Fundort

Die Prüfung sitzt **nicht** in `/bin/init` und **nicht** im Kernel, sondern in `/sbin/init.real`
(47 192 B, PIE, stripped) — dem Original-Init, das beim Wrapper-Bau zur Seite geschoben wurde.
Relevante Strings (Fileoffsets):

| Offset | String |
|---|---|
| `0x809d` | `/bin/init.shfla` |
| `0x80b8` | `Failed to shuffle init` |
| `0x81d0` | `failed loading .shflmap file` |
| `0x81ed` | `failed loading .shfla file` |
| `0x8208` | `invalid .shfla file` |
| `0x821c` | `cannot handle .shfla version` |
| `0x8239` | `.shfla does not match elf` |
| `0x8750` | `gen_blocks_from_shflmap` |
| `0x8768` | `load_analysis` |

### 18.2 Format `init.shfla` (35 007 544 B)

Kopf, 0x28 Byte:

| Offset | Bedeutung |
|---|---|
| `0x00` | Version, muss `2` sein |
| `0x04` | Anzahl Tabelle 1 (`0x478dc` = 293 084) |
| `0x08` | Anzahl Tabelle 2 (`0x1a7437` = 1 733 687) |
| `0x0c` | Anzahl Tabelle 3 (`0xe50` = 3664) |
| `0x10` | Start des Textsegments (`0x2d0310`) |
| `0x18` | Länge des Textsegments (`0x2f79531`) |
| `0x20` | FNV-1a-64 über `elf[0x2d0310 … +0x2f79531]` |

Tabellen: 1) 24 Byte `{off, size, ptr}` ab `0x28`; 2) 16 Byte `{marke, off}`; 3) 64 Byte
Symbolsätze. Die Blockbytes selbst stehen **nicht** in der Datei — sie bleiben im ELF, deshalb
überlebt ein Byte-Patch in `init` und nur der Prüfwert muss nachgezogen werden.

### 18.3 Prüfstelle

`load_analysis` ab `0x3ef0` liest den Kopf und springt bei drei Abweichungen auf `0x41b0`
(Meldung + Rückgabecode 0x12):

| Adresse | Vergleich |
|---|---|
| `0x3f89` | Kopf-`0x10` gegen `0x168(%r14)` (Textstart) |
| `0x3f9d` | Kopf-`0x18` gegen `0x170(%r14)` (Textlänge) |
| `0x3ff6` | berechneter FNV gegen Kopf-`0x20` |

Der Hash ist FNV-1a-64 mit abweichendem Startwert **`0x14650fb0739d0383`** und Primzahl
`0x100000001b3`.

### 18.4 Nachziehen nach einem Patch

~~~python
M=(1<<64)-1; B=0x14650fb0739d0383; P=0x100000001b3
def fnv(b,h=B):
    for x in b: h=((h^x)*P)&M
    return h
sh=bytearray(open('init.shfla.bin','rb').read())
sh[0x20:0x28]=fnv(init[0x2d0310:0x2d0310+0x2f79531]).to_bytes(8,'little')
~~~

### 18.5 Build-Label-Prüfung

`/bin/init` enthält bei `0x2d6392`:

~~~
2d6392: mov $0x1,%edi
2d6397: call ncfg_check_sysfile_integrity
2d639d: mov %eax,%edi
2d639f: call exit
~~~

Also `exit(ncfg_check_sysfile_integrity(1))`; der Status geht über EDI. Erster Versuch
`89 c7` → `b0 01` setzte nur AL und ließ EDI mit Call-Rest stehen. Korrekt ist
`89 c7` → **`31 ff`** (`xor %edi,%edi`), also immer `exit(0)`.

### 18.6 Weitere Korrektur

Der Wrapper übergab `argv[0]="-sh"` an `/bin/sh`. Da `/bin/sh` auf den Dispatcher zeigt, meldete
der Bootvorgang `can not find command -sh`. Richtig ist `argv[0]="sh"`.

### 18.7 Werkzeug `rc4f`

Die Python-Implementierung `fort_rc4` ist für 99 MB zu langsam. Ersatz ist `rc4f.c` (C, `gcc -O2`),
Aufruf `./rc4f <keyhex> <in> <out>`.

**Fallstrick:** Bei der Portierung fehlte `j=0;` nach dem Key-Scheduling. Python setzt `j` für die
Variante `FGT` zurück, C nicht — der Selbsttest (hin und zurück) blieb dabei grün, weil der Fehler
symmetrisch ist. Prüfung deshalb immer gegen bekanntes Klartextmaterial:
`./rc4f <key> <origbody> <out> && cmp <out> <original.rootfs.decrypted.gz>`.
