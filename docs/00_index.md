# Index

Reihenfolge zum Lesen:

1. `01_ueberblick.md` – Ziel, Hardware, Ausgangslage
2. `02_format_analyse.md` – Aufbau der `.out`, Partitionen, gzip/XOR
3. `03_crypto_kette.md` – RC4-layer, Block-XOR, Hashes, was davon bewiesen ist
4. `04_partitionen_ext3.md` – ext3-Inhalt, filechecksum, debugfs
5. `05_repack_workflow.md` – reproduzierbarer Bau des Mod-Images
6. `06_signatur_trailer.md` – FIPS-Trailer; historische Fehlannahme, widerlegt
7. `07_boot_flash.md` – Bootloader-Menü, TFTP, Flash-Ablauf, Level 0
8. `08_roadmap.md` – offene Wege (Boot-Verifikation, Härtung)
9. `09_pruefkette.md` – **vollständige Prüfkette mit Offsets, aktueller Stand**

Wichtig: Ältere Aussagen aus der Ursprungs-MD (`fortigate-200f-backdoor-projekt.md`)
sind teils **überholt** und in `docs/` korrigiert. Siehe `notes/journal.md` für den Verlauf.

Dasselbe gilt für die beiden Wurzeldateien `FortiOS-8.0.3-Custom-Build-Status.md` und
`FortiOS-8.0.3-Custom-Build-Komplettdoku.md`: Archivstand 2026-12-11, Kandidaten
`mod8`/`mod11`, überholt durch `mod.out` und `11`.
10. `10_dropbear.md` – Dropbear, Hostkeys, db-start, root-Hash
11. `11_reproduktion.md` – Durchlauf von Null mit Prüfungen
