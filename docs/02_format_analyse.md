# 02 – Format-Analyse

## Äußere Schicht
Die `.out` ist **ein** gzip-Member. gzip-Kopf mit FNAME
`FG200F-8.00-FW-build0253-261125-patch03-F-260421` (59 Byte), dann DEFLATE-Daten.
Nach dem Stream 2334 Byte `unused_data` = FIPS-Trailer.

## Nach dem Entpacken (gzip → Chiffrat)
- Länge exakt `P1 = 268435968` B = 512-B-MBR + 256 MiB.
- `decrypted.bin` ist das Ergebnis nach Block-XOR-Decrypt: **268 438 302 B**
  (268 435 968 B P1 + 2334 B Trailer), also 256 MiB, nicht 512 MiB.
- MBR-Kopf: `00000000 00000f00 00000000 ff00aa55 …`; `ff00aa55` bei Offset 12.
- Partition 1 = ext3 ab Offset 512; ext3-Superblock-Magic `53ef` im Image @1592
  (Superblock 1024 B nach Partitionsstart).
- Partition 2 = Daten, im `.out` **nicht** enthalten (Recovery überschreibt P2 nicht).

## Überholte Aussage
Die Ursprungs-MD nannte die 512 Byte „Pad-Block, kein Partitionsinhalt". Real ist es der
**MBR/Partitionstabellen-Kopf**, gefolgt von der ext3. Der Block-XOR läuft über
MBR **und** ext3, also über den ganzen `P1`-Bereich.

## Fenster beim Überschreiben

Die ext3 wird immer im Fenster `[512, 512+256 MiB)` ersetzt, nie ab 0 — der MBR bleibt
unangetastet. Der Trailer ab `P1` bleibt ebenfalls unverändert.

## Beweis
`decrypt` des Original-Bodys (gzip → XOR) ergibt in den ersten Bytes den MBR
(`0000000000000f00…`), und `match P1`/`no diff` gegen `decrypted.orig.bin` ist im
gesamten `P1` exakt — siehe `notes/journal.md`.
