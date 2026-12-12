# 08 – Roadmap

Die Hauptkette ist gelöst (`09`). Offen bleibt der letzte Boot-Schritt und die Härtung.

## Offen
1. `mod.out` flashen (129032976 B, SHA256 `158a4d3d…`) und Boot bis Login prüfen (Shell auf `ttyS0`, Dropbear 2222).
2. `get system status` (muss build0253 zeigen), Schreibtest `/data2`.
3. Prüfen, ob nach dem Boot weitere Prüfungen greifen (z. B. `fos_ima` im Betrieb).

## Optional
4. `.db.x` selbst als CMS signieren, statt das Gate zu NOPen — dann ist der Kernel-Patch
   bei `0x7399a2` entbehrlich.
5. `init.shfla` nicht nachrechnen, sondern mit dem Originalwerkzeug neu erzeugen, falls
   ein Werkzeug dafür auftaucht.
6. Signaturkette des Bootloaders selbst untersuchen (Level 0, `flatkc.chk`-Herkunft).

## Sackgassen (nicht weiter verfolgen)
- Trailer-Neusignatur ohne privaten Fortinet-Key.
- Shell-Skript als `/sbin/init` (kein `/bin/sh` zum Exec-Zeitpunkt).
- `set_inode_field size` vor `rm` (Inode wird neu vergeben).
