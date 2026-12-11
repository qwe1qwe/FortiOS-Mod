# 01 – Überblick

## Ziel
Root-Shell auf `ttyS0` **vor** dem echten init, ohne Login, dauerhaft — durch
modifiziertes rootfs in der Original-Firmware. Zusätzlich Dropbear auf Port 2222
mit fest hinterlegtem root-Hash.

## Hardware

| | Gerät A (Repo-Ursprung) | Gerät B (aktueller Build) |
|---|---|---|
| Modell | FortiGate 200F | FortiGate 200F |
| Seriennummer | FG200FT923925135 | FG200FT921901805 |
| BIOS | 05000101 | 05000008 |
| Auslieferung | v7.4.11 build2878 | v7.2.6 build1575 |
| Konsole | seriell 9600 8N1 | seriell, RJ45 |

Basis-Firmware für den Mod: `FGT_200F-v8.0.3.F-build0253-FORTINET.out`.
Arbeitsumgebung: WSL/Ubuntu, TFTP extern.

## Träger der Modifikation

`/sbin/init` als **statisch gelinkter ELF-Wrapper** (`musl-gcc -static -O2`), nicht als
Shell-Skript. Grund: `/bin` existiert beim Exec von `/sbin/init` noch nicht — es wird erst
von `init.real` aus `bin.tar.xz` entpackt. Ein `#!/bin/sh`-Skript scheitert mit ENOENT.

Der Wrapper:

1. `fork()` → Kind wird Helfer (eigenes `setsid`, wartet auf `/bin/sh`, startet
   `/bin/db-start` und eine Shell auf `/dev/ttyS0`, schläft endlos).
2. Elternprozess `execv("/sbin/init.real", argv)` — damit wird `init.real` PID 1 und
   beendet sich nicht; sonst `Attempted to kill init`.

`/sbin/init.real` = Original-init (47 192 B, PIE). Es enthält auch den Shuffler für
`/bin/init`; Details in `09`.

## Stand
Flashen, Bootloader, Kernel-IMA und Userspace-Prüfung sind gelöst (`mod13.out`).
Die frühere Aussage „jeder Mod wird abgelehnt, Signatur-/FIPS-Ebene" ist überholt.
