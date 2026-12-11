# FortiGate 200F – Firmware-Modding (v8.0.3)

Reverse-Engineering- und Repack-Projekt für ein FortiGate 200F im Labor.
Ziel: eigenes rootfs (Root-Shell auf serieller Konsole) in
`FGT_200F-v8.0.3.F-build0253-FORTINET.out` einpflanzen, korrekt versiegeln, flashen.

> **Status 2026-12-09:** Payload und Repack sind byte-exakt bewiesen.
> Die Box **verweigert** den Mod beim Flash (`Initializing firmware ...` / Hänger).
> Ursache: FIPS-Trailer-Signatur über Partition 1 bricht mit geändertem rootfs.
> Das **Original** 8.0.3 wird akzeptiert — das Modell/Versionsdelta ist NICHT die Ursache.

## Format (kurz)

`.out` = **ein** gzip-Member über `P1 = 268435968` Byte (512-B-MBR + 256 MiB ext3),
darunter **512-Byte-Block-XOR** (Bishop-Fox, `prev`=Chiffratbyte, `prev=0xFF` je Block).
Danach 2334-B-FIPS-Trailer (Public-Keys + RSA-Signaturblöcke).

## Was byte-bewiesen funktioniert

- Entpacken/Entschlüsseln, ext3 via `debugfs`, rootfs neu (FGT-RC4 + gzip), Rückeinbau.
- Repack: XOR-Inverse + gzip + Trailer.
- Gegenprobe: entschlüsseltes `mod.out[:P1]` == `dec.mod2.bin[:P1]` → `no diff`.

## Was blockt

- Gültige Signatur über die geänderte Partition. Doku dazu: `docs/06_signatur_trailer.md`.
- Bekannte Gegenmaßnahme-Kandidaten: Bootloader Security-Level 0, `flatkc`-Check-Bypass.

## Struktur

| Pfad | Inhalt |
|------|--------|
| `docs/` | Analyse, Format, Krypto, Workflow, Signatur, Boot, Roadmap |
| `scripts/` | Werkzeuge (unpack/decrypt/enc/fortipack/verify) |
| `keys/` | Public Keys (Kernel + Trailer) |
| `notes/journal.md` | chronologisches Protokoll inkl. Sackgassen |

## Disclaimer

Laborprojekt, keine Garantie. Vor jedem Mod-Flash Original-Rückfallebene sicherstellen.

Details siehe `docs/00_index.md`.
