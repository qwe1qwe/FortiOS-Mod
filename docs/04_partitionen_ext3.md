# 04 – ext3 / filechecksum

## Partition 1 (Boot/System, ext3)
Enthält u. a. `flatkc` (Kernel), `rootfs.gz`, `datafs.tar.gz`, `filechecksum`.
Arbeit erfolgt an einer **Kopie** `p1.mod.ext3`; Original `p1.orig.ext3` bleibt.

## debugfs-Workflow (Inhalt + Inode-Größe)
/```bash
cp build/p1.orig.ext3 build/p1.mod.ext3
debugfs -w -R "set_inode_field rootfs.gz size <NEWLEN>" build/p1.mod.ext3
debugfs -w -R "rm rootfs.gz" build/p1.mod.ext3
debugfs -w -R "write /tmp/rootfs.new.gz rootfs.gz" build/p1.mod.ext3
debugfs -R "dump rootfs.gz /tmp/check.gz" build/p1.mod.ext3
sha256sum /tmp/check.gz /tmp/rootfs.new.gz   # muß gleich sein
/```
Danach `filechecksum` der Datei anpassen (Format `/rootfs.gz,CRC32,0x<neu>`), sonst
Abbruch durch File-Integrity. In der Praxis ist die Flash-Blockade aber der
Trailer/Signatur (kommt **vor** dem Boot).

## Wichtige Größen
- `P1 = 268435968` (MBR 512 + 256 MiB ext3)
- rootfs orig ~100.429.181 B, mod ~100.285.970 B
- ext3 stets 268435456 B; Überschreiben immer im Fenster `[512, 512+256MiB)`

## Sackgassen
- `mknod` unter `/mnt/c` (DrvFs) scheitert → auf ext4 (`/opt/fw`) arbeiten, `cpio` dort.
- `cpio`-Muster: `dev` greift nur den Eintrag, nicht Kinder → `'dev/*'` oder alles extrahieren.
