# keys/

Alle Werte oeffentlich, keine Secrets.

- rc4.key - 32 B Block-XOR-Key der aeusseren gzip/XOR-Ebene.
- trailer_pub_1.pem, trailer_pub_2.pem - die zwei RSA-Public-Keys A/B des FIPS-Trailers.
- rsa_pub.der - ForensiK-Pubkey (2048 bit, e=65537) aus flatkc; verifiziert die rootfs-Signatur.
- rc4_rootfs.key - 32 B FORT-RC4-Key fuer rootfs.gz. Quelle ist **nicht** flatkc, sondern
  das Feld `@0xE0` des 256-Byte-Signaturblocks am Ende von rootfs.gz (nach RSA-Öffnen lesbar).

## Erzeugung
python3 scripts/extract_flatkc_keys.py ../forti/backup/flatkc
Pruefen: openssl rsa -pubin -inform DER -in keys/rsa_pub.der -noout -text  -> "2048 bit"

## Fehlt
Private Fortinet-Keys (Neusignatur nicht moeglich).
