# 04 – ext3 / filechecksum

## Partition 1 (Boot/System, ext3)
Enthält u. a. `flatkc` (Kernel), `rootfs.gz`, `datafs.tar.gz`, `filechecksum`.
Arbeit erfolgt an einer **Kopie** `p1.mod.ext3`; Original `p1.orig.ext3` bleibt.

## debugfs-Workflow (Inhalt + Inode-Größe)
/```bash
cp build/p1.orig.ext3 build/p1.mod.ext3
debugfs -w -R "rm rootfs.gz" build/p1.mod.ext3
debugfs -w -R "write /tmp/rootfs.new.gz rootfs.gz" build/p1.mod.ext3
debugfs -w -R "sif rootfs.gz mode 0100444" build/p1.mod.ext3
debugfs -w -R "sif rootfs.gz uid 0" build/p1.mod.ext3
debugfs -w -R "sif rootfs.gz gid 0" build/p1.mod.ext3
debugfs -w -R "sif rootfs.gz dtime 0" build/p1.mod.ext3
debugfs -R "dump rootfs.gz /tmp/check.gz" build/p1.mod.ext3
sha256sum /tmp/check.gz /tmp/rootfs.new.gz   # muß gleich sein
/```
`set_inode_field size` vor dem `rm` ist wirkungslos, weil die Inode danach neu vergeben wird.
`dtime 0` ist Pflicht, sonst meldet `e2fsck` „in use but dtime set".

Danach `filechecksum` (`/rootfs.gz,CRC32,0x<neu>`) **und** `.db` (SHA512) nachziehen.

Die Blockade liegt **nicht** vor dem Boot: geflasht wird durchgelaufen, der Abbruch passiert
im Kernel und im Userspace (siehe `09`).

## Wichtige Größen
- `P1 = 268435968` (MBR 512 + 256 MiB ext3)
- rootfs orig ~100.429.181 B, mod ~100.285.970 B
- ext3 stets 268435456 B; Überschreiben immer im Fenster `[512, 512+256MiB)`

## Sackgassen
- `mknod` unter `/mnt/c` (DrvFs) scheitert → auf ext4 (`/opt/fw`) arbeiten, `cpio` dort.
- `cpio`-Muster: `dev` greift nur den Eintrag, nicht Kinder → `'dev/*'` oder alles extrahieren.
