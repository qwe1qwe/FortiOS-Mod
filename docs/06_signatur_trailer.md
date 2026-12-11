# 06 – FIPS-Trailer & Signatur (offen)

## Struktur (2334 B, verkettete Signaturblöcke)
| Offset | Inhalt |
|--------|--------|
| 0x0000 | ABCDEFG_FIPS0101 + "1 2 127 451 256" + PEM-Key A, Block 256 B |
| 0x02f4 | "=l   1 256P" + Block 256 B |
| 0x0400 | ZYXWVUT_FIPS01001027 + ABCDEFG_FIPS0100 … + PEM-Key B |
| 0x0700 | "   1 256" + "@" + Block 256 B |
| 0x0814 | ZYXWVUT_FIPS01001027 + Block bis Ende |

Die 256-B-Blöcke sind verkettete RSA-Werte (Block n+1 referenziert Teile von n).
Der 16-B-Rest 58f36b4b… ist Teil des Schlußblocks, kein simpler Content-Hash.

## Blockade
Geändertes rootfs -> Signaturen passen nicht -> Wrong image / Hänger Initializing firmware.
Original ist signiert und läuft. FIPS-CC = disable, blockt trotzdem.

## Ausgeschlossen
- Versionsdelta (Original 8.0.3 wird akzeptiert).
- filechecksum-CRC (Abbruch vor dem Boot, CRC zudem neu gesetzt).

## Wege
1. Bootloader Security-Level 0 (U) vor T — offen.
2. flatkc-Check patchen (08).
3. Neusignatur mit privatem Key (nicht vorhanden).
