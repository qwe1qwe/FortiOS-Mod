# 08 – Roadmap

1. Level-0-Test mit Mod: U->0, dann T. Schnell, reversibel, Wirksamkeit offen.
2. flatkc-Check-Bypass (Hauptweg, falls 1 scheitert): Prüfroutine (ARM64) zu
   filechecksum/Trailer lokalisieren, Branch/NOP. Dann rootfs + flatkc-Patch,
   filechecksum für beide neu, packen. Risiko: Bootloader prüft evtl. weiter.
3. Alternative: nur P1 per Recovery tauschen, P2 unangetastet.
4. Perspektivisch: privater Key / Signatur.

## Sofort-Todo
- get system status nach D-Boot -> 8.0.3?
- Console-Name prüfen: cat /proc/cmdline, ls -l /dev/ttyS*.
- Level-0 jetzt oder flatkc-RE.
