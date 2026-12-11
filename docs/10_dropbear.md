# 10 – Dropbear, Hostkeys, db-start

Dropbear lauscht nur auf Port 2222, gebunden an `0.0.0.0`, mit fest eingebauten Hostkeys
in `/bin`. Der root-Zugang läuft über einen festen Hash, den `db-start` beim Boot schreibt.

## Bau

~~~bash
tar xf dropbear-2024.86.tar.bz2 && cd dropbear-2024.86
./configure --disable-zlib --disable-syslog --disable-lastlog --disable-utmp \
            --disable-wtmp --disable-wtmpx
make PROGRAMS="dropbear dropbearkey" STATIC=1 CC="musl-gcc -static -no-pie"
strip dropbear dropbearkey
~~~

Prüfung: `readelf -d dropbear | grep -c NEEDED` → `0` (statisch), `file dropbear` zeigt
`statically linked`.

## Hostkeys

~~~bash
./dropbearkey -t rsa -f hostkey_rsa -s 2048
./dropbearkey -t ed25519 -f hostkey_ed25519
~~~

Beide nach `./bin/hostkey_rsa` und `./bin/hostkey_ed25519` im Tarball, Modus 0600.

## `db-start`

~~~sh
#!/bin/sh
mkdir -p /data/etc /data/run
printf 'root:%s:19000:0:99999:7:::\n' \
  '$6$7s/bySdWRikXtDyy$ihJ/yJ7MWiockPocTYuYZDhyMF/Vs5dr3FbcIVeNQpWVbXZd893aWxwEGyE0vR4Fz4rckODSs0x1a1kuLCjcr.' \
  > /data/etc/shadow
chmod 600 /data/etc/shadow
exec /bin/db -r /bin/hostkey_rsa -r /bin/hostkey_ed25519 -p 2222 -P /data/run/db.pid -F
~~~

Der Hash steht in einfachen Anführungszeichen, sonst expandiert die Shell `$6$`.

Ablage im Tarball: `./bin/db` (Dropbear, 0744), `./bin/db-start` (0744),
`./bin/hostkey_rsa`, `./bin/hostkey_ed25519` (0600).

## Prüfeinträge

`hash_bin.sha256` braucht für alle vier Dateien eine Zeile:
`/bin/db`, `/bin/db-start`, `/bin/hostkey_rsa`, `/bin/hostkey_ed25519`.
Fehlt eine, meldet der Kernel `Suspicious Executable File … is missing hash`.

## Kontrolle nach dem Boot

~~~bash
ssh -p 2222 root@<ip>       # Passwort aus dem Hash
get system status           # muss build0253 zeigen
touch /data2/probe && sync
~~~
