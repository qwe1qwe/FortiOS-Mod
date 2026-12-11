# 01 – Überblick

## Ziel
Root-Shell auf `ttyS0` **vor** dem echten init, ohne Login, dauerhaft — durch
modifiziertes rootfs in der Original-Firmware.

## Hardware
- Modell: FortiGate 200F, Serial `FG200FT923925135`, BIOS `05000101`, PN `P25129-01`.
- Auslieferung: v7.4.11 build2878 (GA.M), „Firmware Signature: certified".
- Basisfirmware für den Mod: `FGT_200F-v8.0.3.F-build0253-FORTINET.out`.
- Konsole: seriell 9600 8N1, RJ45-Console.
- Arbeitsumgebung: WSL/Ubuntu auf Host, TFTP extern auf `192.168.1.254` (MGMT).

## Ausgangslage
`forticrack_8.0.3.py` ist reiner Entschlüsseler (kein Pack-Modus). Encrypt/Repack
wurde eigenständig gebaut (`scripts/fortipack.py`) und byte-bewiesen.

## Stand
Original 8.0.3 wird von der Box akzeptiert (Rückfallebene). Jeder Mod mit geändertem
rootfs wird abgelehnt (`Wrong image for this model` bzw. Hänger bei
`Initializing firmware ...`) — Signatur-/FIPS-Trailer-Ebene. Siehe `06`.

## Träger der Modifikation
`/sbin/init`-Wrapper (kein ELF-Patch):

/```sh
# /sbin/init
#!/bin/sh
( exec setsid sh -c 'while :; do sh -i </dev/ttyS0 >/dev/ttyS0 2>&1; sleep 1; done' ) &
exec /sbin/init.real "\$@"
/```

`/sbin/init.real` = Original-init. Console-Namen bei Bedarf prüfen
(`/proc/cmdline`, `ls -l /dev/ttyS*`).
