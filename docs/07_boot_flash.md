# 07 – Boot & Flash

## Menü
C R T F B I Q H (+ U Security Level, R Restricted, S Baudrate).

## Ablauf (TFTP, Menü T)
- Datei auf externem TFTP-Host 192.168.1.254 (MGMT), nicht am WSL-Host.
- T = Firmware-Transfer (nicht G).
- Danach "Total 262144kB unzipped." und [D/B/R]: D=schreiben+default, B=Backup, R=nur booten.

## Vor Mod-Flash
- Box auf 8.0.3, Config gesichert/verworfen.
- U -> 0 zwingend vor T.
- Nach Flash: Enter -> Root-Shell? id = uid=0.

## Beobachtet
- Mod: geladen, dann "Wrong image for this model", kein Install.
- Original: geladen, akzeptiert. F (Format) leert Boot-Gerät -> Image zwingend nachladen.
